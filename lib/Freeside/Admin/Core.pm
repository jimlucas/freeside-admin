package Freeside::Admin::Core;
use strict;
use warnings;
use MIME::Base64 qw(decode_base64);
use FS::UID qw(preuser_setup dbh);
use FS::Record qw(qsearchs);
use FS::CurrentUser;
use FS::cust_main;
use FS::cust_pkg;
use FS::cust_svc;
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
  +{id=>0+$r->custnum,name=>$r->name,status=>$r->status_label,balance=>0+$r->balance};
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
sub customers {
  my ($u,$q,$page)=@_;
  $q=substr($q,0,200);
  $page=1 unless $page =~ /\A[1-9][0-9]{0,4}\z/;
  my $where=scope($u);
  my $like='%'.$q.'%';
  my $filter="(CAST(custnum AS text) LIKE ? OR COALESCE(company,'') ILIKE ? OR CONCAT_WS(' ',first,last) ILIKE ?)";
  my $ids=dbh()->selectcol_arrayref("SELECT custnum FROM cust_main WHERE ($where) AND $filter ORDER BY custnum DESC LIMIT 51 OFFSET ?",undef,($like)x3,($page-1)*50);
  my $more=@$ids>50; pop @$ids if $more;
  +{page=>0+$page,more=>$more?1:0,rows=>[map { summary(record($_)) } @$ids]};
}
sub customer {
  my ($u,$id)=@_;
  return unless $id =~ /\A[0-9]{1,10}\z/;
  my $where=scope($u);
  my ($allowed)=dbh()->selectrow_array("SELECT custnum FROM cust_main WHERE ($where) AND custnum=?",undef,$id);
  return unless $allowed;
  my $r=record($allowed) or return;
  my $out=summary($r);
  $out->{packages}=[map {
    my $p=$_;
    +{id=>0+$p->pkgnum,name=>$p->part_pkg->pkg,status=>$p->status,
      services=>[map { +{id=>0+$_->svcnum,name=>$_->part_svc->svc} } $p->cust_svc]}
  } $r->all_pkgs];
  $out;
}
1;
