package Freeside::Admin::AdvancedSearch;
use strict;
use warnings;
use FS::UID qw(dbh);
use FS::cust_main;
use FS::cust_pkg;
sub agents {
  my ($u)=@_;
  my $scope=$u->agentnums_sql(table=>'cust_main');
  return dbh()->selectall_arrayref("SELECT DISTINCT agent.agentnum AS id, agent.agent AS name FROM agent JOIN cust_main USING (agentnum) WHERE ($scope) ORDER BY name",{Slice=>{}});
}
sub search {
  my ($u,$p)=@_;
  my @where=($u->agentnums_sql(table=>'cust_main'));
  my @bind;
  my $mode=$p->{match}||'partial';
  die 'Invalid match mode' unless $mode =~ /\A(?:exact|partial|prefix)\z/;
  my $predicate=sub {
    my ($field,$value)=@_;
    $value =~ s/([!%_])/!$1/g;
    $value=($mode eq 'partial'?'%':'').$value.($mode ne 'exact'?'%':'');
    push @bind,$value;
    return "$field ILIKE ? ESCAPE '!'";
  };
  my $count=0;
  for my $key (qw(custnum agent_custid first last company)) {
    next unless length($p->{$key}//'');
    push @where,$predicate->("CAST(cust_main.$key AS text)",$p->{$key}); $count++;
  }
  if (length($p->{contact}//'')) {
    push @where,"EXISTS (SELECT 1 FROM cust_contact cc JOIN contact c USING (contactnum) WHERE cc.custnum=cust_main.custnum AND ".$predicate->("CONCAT_WS(' ',c.first,c.last)",$p->{contact}).")"; $count++;
  }
  if (length($p->{email}//'')) {
    my $a=$predicate->('i.dest',$p->{email}); my $b=$predicate->('e.emailaddress',$p->{email});
    push @where,"(EXISTS (SELECT 1 FROM cust_main_invoice i WHERE i.custnum=cust_main.custnum AND i.dest <> 'POST' AND $a) OR EXISTS (SELECT 1 FROM cust_contact cc JOIN contact_email e USING (contactnum) WHERE cc.custnum=cust_main.custnum AND $b))"; $count++;
  }
  if (length($p->{phone}//'')) {
    my $v=$p->{phone}; $v =~ s/[^0-9]//g; die 'Invalid phone' unless length $v;
    my @phone=map {$predicate->("regexp_replace(COALESCE(cust_main.$_,''),'[^0-9]','','g')",$v)} qw(daytime night mobile fax);
    my $cp=$predicate->("regexp_replace(cp.phonenum,'[^0-9]','','g')",$v);
    push @where,'('.join(' OR ',@phone)." OR EXISTS (SELECT 1 FROM cust_contact cc JOIN contact_phone cp USING (contactnum) WHERE cc.custnum=cust_main.custnum AND $cp))"; $count++;
  }
  my @address;
  for my $key (qw(address1 address2 city state zip)) {
    next unless length($p->{$key}//'');
    push @address,$predicate->("l.$key",$p->{$key}); $count++;
  }
  if (@address) {
    my $type=$p->{address_type}||'both';
    die 'Invalid address type' unless $type =~ /\A(?:both|billing|service)\z/;
    my @loc;
    push @loc,'l.locationnum=cust_main.bill_locationnum' if $type ne 'service';
    push @loc,'l.locationnum=cust_main.ship_locationnum OR l.locationnum IN (SELECT locationnum FROM cust_pkg WHERE cust_pkg.custnum=cust_main.custnum AND '.FS::cust_pkg->ncancelled_recurring_sql.')' if $type ne 'billing';
    push @where,'EXISTS (SELECT 1 FROM cust_location l WHERE l.custnum=cust_main.custnum AND ('.join(' OR ',@loc).') AND '.join(' AND ',@address).')';
  }
  if (length($p->{agent}//'')) {
    die 'Invalid agent' unless $p->{agent}=~/\A[0-9]{1,9}\z/;
    push @where,'cust_main.agentnum=?'; push @bind,$p->{agent}; $count++;
  }
  if (length($p->{status}//'')) {
    die 'Invalid status' unless grep {$_ eq $p->{status}} FS::cust_main->statuses;
    my $method=$p->{status}.'_sql'; push @where,FS::cust_main->$method(); $count++;
  } elsif (!$p->{cancelled}) { push @where,FS::cust_main->uncancel_sql; }
  die 'Search criteria required' unless $count || $u->access_right('List all customers');
  my $direction=($p->{direction}||'') eq 'desc' ? 'DESC' : 'ASC';
  my %sort=(name=>['LOWER(last)','LOWER(first)'],number=>['custnum'],company=>['LOWER(company)'],newest=>['custnum'],status=>['('.FS::cust_main->cust_status_sql.')'],balance=>['('.FS::cust_main->balance_sql.')']);
  my $order=join(', ',map {"$_ $direction NULLS LAST"} @{$sort{$p->{sort}||'name'}||$sort{name}}).', custnum ASC';
  my $page=$p->{page}||1; $page=1 unless $page=~/\A[1-9][0-9]{0,4}\z/;
  my $size=$p->{size}||50; $size=50 unless $size=~/\A(?:25|50|100)\z/;
  my $ids=dbh()->selectcol_arrayref('SELECT custnum FROM cust_main WHERE ('.join(') AND (',@where).") ORDER BY $order LIMIT ? OFFSET ?",undef,@bind,$size+1,($page-1)*$size);
  my $more=@$ids>$size; pop @$ids if $more;
  return {page=>0+$page,more=>$more?1:0,rows=>[map { Freeside::Admin::Core::summary(Freeside::Admin::Core::record($_)) } @$ids]};
}
1;
