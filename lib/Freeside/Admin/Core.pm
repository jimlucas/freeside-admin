package Freeside::Admin::Core;
use strict;
use warnings;
use MIME::Base64 qw(decode_base64);
use FS::UID qw(preuser_setup dbh);
use FS::Record qw(qsearch qsearchs);
use FS::CurrentUser;
use FS::cust_main;
use FS::cust_pkg;
use FS::cust_svc;
use FS::Conf;
use Freeside::Admin::CustomerSearch;
use Freeside::Admin::Package;
use Freeside::Admin::Location;
sub secret {
  open my $fh,'<','/dev/urandom' or die $!;
  read($fh,my $bytes,32)==32 or die 'random read failed';
  unpack('H*',$bytes);
}
sub authenticate {
  my ($encoded)=@_;
  return unless length($encoded)<8192;
  my ($name,$pass)=split /:/,decode_base64($encoded),2;
  return unless defined($pass) && length($pass) && $name =~ /\A[\w.-]{1,128}\z/ && $name !~ /\Afs_/;
  initialize();
  require FS::Auth;
  return unless FS::Auth->authenticate($name,$pass);
  return employee($name);
}
sub initialize {
  $FS::CurrentUser::CurrentUser=undef;
  preuser_setup();
  my $db=dbh();
  $db->{RaiseError}=1;
  die 'PostgreSQL required' unless $db->{Driver}{Name} eq 'Pg';
  # Discard the initialization transaction before establishing read-only mode.
  $db->rollback unless $db->{AutoCommit};
  $db->do('SET default_transaction_read_only = on');
  $db->do('SET TRANSACTION READ ONLY') unless $db->{AutoCommit};
  die 'Read-only default guard failed' unless $db->selectrow_array('SHOW default_transaction_read_only') eq 'on';
  die 'Read-only guard failed' unless $db->selectrow_array('SHOW transaction_read_only') eq 'on';
}
sub employee {
  my ($name)=@_;
  return unless defined($name) && $name =~ /\A[\w.-]{1,128}\z/ && $name !~ /\Afs_/;
  return unless qsearchs('access_user',{username=>$name,disabled=>''});
  FS::CurrentUser->load_user($name);
}
sub proxy_authenticate {
  my ($name)=@_;
  initialize();
  employee($name);
}
sub scope { $_[0]->agentnums_sql(table=>'cust_main') }
sub record {
  my ($id)=@_;
  qsearchs('cust_main',{custnum=>$id});
}
sub summary {
  my ($r)=@_;
  +{id=>0+$r->custnum,name=>$r->name,status=>$r->ucfirst_status,balance=>0+$r->balance};
}
sub dashboard {
  my ($u)=@_;
  my $where=scope($u);
  my $db=dbh();
  my ($count)=$db->selectrow_array("SELECT count(*) FROM cust_main WHERE $where");
  my $balance=FS::cust_main->balance_sql;
  my ($owed)=$db->selectrow_array("SELECT COALESCE(SUM(GREATEST(0, $balance)),0) FROM cust_main WHERE $where");
  my $ids=$db->selectcol_arrayref("SELECT custnum FROM cust_main WHERE $where ORDER BY custnum DESC LIMIT 10");
  +{count=>0+$count,owed=>0+$owed,recent=>[map { summary(record($_)) } @$ids]};
}
sub customers { Freeside::Admin::CustomerSearch::customers(@_) }
sub customer {
  my ($u,$id,$show_old)=@_;
  return unless $id =~ /\A[0-9]{1,10}\z/;
  my $where=scope($u);
  my ($allowed)=dbh()->selectrow_array("SELECT custnum FROM cust_main WHERE ($where) AND custnum=?",undef,$id);
  return unless $allowed;
  my $r=record($allowed) or return;
  my $out=summary($r);
  my @packages=$r->all_pkgs;
  # The workspace opts into display filtering. Preserve the original API
  # response for clients calling /customers/:id without a display option.
  if (defined $show_old) {
    my $protected=Freeside::Admin::Package::protected_locations($r->bill_locationnum,$r->ship_locationnum,@packages);
    my %by_id=map { $_->pkgnum=>$_ } @packages;
    my %future_target=map { $_->change_to_pkgnum=>1 } grep { $_->change_to_pkgnum } @packages;
    my ($visible,$older)=Freeside::Admin::Package::display_packages($show_old,time,@packages);
    @packages=@$visible;
    $out->{older_cancelled_count}=$older;
    my $conf=FS::Conf->new;
    $out->{package_display}=Freeside::Admin::Package::display_preferences($u,$conf);
    $out->{package_display}{display_times}=Freeside::Admin::Package::display_times($u,$conf);
    $out->{package_display}{default_locationnum}=0+($r->ship_locationnum||0);
    my $can_change=$u->access_right('Change customer package');
    my $service_locations=Freeside::Admin::Package::service_location_ids($r->ship_locationnum,@packages);
    my %locations=map {
      my $loc=$_;
      $loc->locationnum=>+{
        %{Freeside::Admin::Location::serialize($loc)},
        ($out->{package_display}{group_by_location}
          ? %{Freeside::Admin::Package::location_header($loc,$r,$can_change,$protected)}
          : ())
      }
    } grep { $service_locations->{$_->locationnum} } $r->cust_location;
    $out->{package_display}{default_location}=$locations{$r->ship_locationnum||0}
      if $out->{package_display}{group_by_location};
    my %actors;
    my $actor=sub {
      my ($current,$old,$date)=@_;
      my $key=join(':',$current->pkgnum,$old->pkgnum,$date);
      $actors{$key}=Freeside::Admin::Package::change_actor(dbh(),$allowed,$current->pkgnum,$old->pkgnum,$date)
        unless exists $actors{$key};
      return $actors{$key};
    };
    $out->{packages}=[map {
      +{ %{Freeside::Admin::Package::serialize($_)},
         %{Freeside::Admin::Package::display_location($_->locationnum,\%locations,$r->ship_locationnum)},
         %{Freeside::Admin::Package::package_controls($_,$u,$future_target{$_->pkgnum})},
         %{Freeside::Admin::Package::package_history($_,\%by_id,$actor)},
         dates=>Freeside::Admin::Package::package_dates($_),
         edit=>Freeside::Admin::Package::package_edit_data($_,$u,$conf,$future_target{$_->pkgnum}) }
    } @packages];
    # Query shared dropdown choices once, only if a permitted visible
    # package has the corresponding control. Never query unscoped sales.
    my $options={};
    if (grep { $_->{edit}{can_add_discount} } @{$out->{packages}}) {
      $options->{discounts}=[map { +{id=>0+$_->discountnum,label=>$_->description} }
        qsearch({table=>'discount',hashref=>{disabled=>''},order_by=>'ORDER BY discountnum'})];
      $options->{custom_discount}=$u->access_right('Custom discount customer package')?1:0;
      $options->{money_char}=$conf->config('money_char')||'$';
    }
    if (grep { $_->{edit}{can_change_salesperson} } @{$out->{packages}}) {
      $options->{salespeople}=[map { +{id=>0+$_->salesnum,label=>$_->salesperson} }
        qsearch({table=>'sales',hashref=>{disabled=>''},
          extra_sql=>' AND '.$u->agentnums_sql,order_by=>'ORDER BY salesperson'})];
    }
    $out->{package_display}{edit_options}=$options;
  } else {
    $out->{packages}=[map { Freeside::Admin::Package::serialize($_) } @packages];
  }
  $out;
}
1;
