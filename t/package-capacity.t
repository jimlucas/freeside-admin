use strict;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/../lib";
use Freeside::Admin::Package;

{ package TestRecord;
  our $AUTOLOAD;
  sub new { my ($class,%fields)=@_; bless \%fields,$class }
  sub AUTOLOAD {
    my ($self)=@_; (my $field=$AUTOLOAD)=~s/.*:://;
    return if $field eq 'DESTROY';
    return $self->{$field};
  }
  sub get { $_[0]->{$_[1]} }
  sub pkg_svc { @{$_[0]->{pkg_svc} || []} }
  sub cust_svc { @{$_[0]->{cust_svc} || []} }
  sub label { die 'label unavailable' if $_[0]->{bad_label}; ('name',$_[0]->{label}) }
}
sub rec { TestRecord->new(@_) }
sub def { rec(svcpart=>$_[0],svc=>$_[1],svcdb=>$_[2]) }
sub allowance { rec(svcpart=>$_[0]->svcpart,part_svc=>$_[0],quantity=>$_[1]) }
sub instance { rec(svcnum=>$_[0],svcpart=>$_[1]->svcpart,part_svc=>$_[1],label=>$_[2],bad_label=>$_[3]) }
my $sip=def(10,'SIP login','svc_acct');
my $did=def(20,'DID','svc_phone');
my $email=def(30,'Mailbox','svc_acct');
my $forward=def(40,'Forward','svc_forward');
my $legacy=def(50,'Old service','svc_external');
my $circuit=def(60,'Circuit','svc_circuit');
my $zero=def(70,'Unrelated','svc_acct');
my $definition=rec(pkg=>'Business',pkg_svc=>[
  allowance($sip,1),allowance($did,10),allowance($email,20),
  allowance($forward,50),allowance($circuit,1),allowance($zero,0)
]);
my $p=rec(pkgnum=>42,part_pkg=>$definition,quantity=>1,status=>'active',cancel=>0,cust_svc=>[
  instance(101,$sip,'user'),instance(102,$did,'8145550101'),
  instance(103,$did,'8145550102'),instance(104,$legacy,'old'),
  instance(105,$circuit,undef,1),instance(106,$circuit,'extra')
]);
my $data=Freeside::Admin::Package::serialize($p);
my %g=map { $_->{svcpart}=>$_ } @{$data->{service_definitions}};
is($data->{id},42,'package id retained');
is($data->{status},'active','native status retained');
is_deeply([map { $_->{svcpart} } @{$data->{service_definitions}}],[10,20,30,40,60,50],'configured definitions first, retired definition last, zero quantity omitted');
is_deeply([@{$g{10}}{qw(provisioned allowed remaining)}],[1,1,0],'fully provisioned');
is_deeply([@{$g{20}}{qw(provisioned allowed remaining)}],[2,10,8],'partial DID capacity');
is_deeply([@{$g{30}}{qw(provisioned allowed remaining)}],[0,20,20],'unprovisioned mailbox distinct from SIP service of same table');
is_deeply([@{$g{40}}{qw(provisioned allowed remaining)}],[0,50,50],'unprovisioned forwards');
is_deeply([@{$g{50}}{qw(configured provisioned allowed remaining)}],[0,1,0,0],'retired service retained');
is_deeply([@{$g{60}}{qw(provisioned allowed remaining)}],[2,1,0],'over allowance retained, remaining not negative');
is(scalar @{$data->{services}},6,'all existing instances preserved');
is($data->{services}[1]{label},'8145550101','native service identifier');
is($data->{services}[4]{label},'','label error retains instance with empty identifier');
$p->{quantity}=2;
$data=Freeside::Admin::Package::serialize($p);
%g=map { $_->{svcpart}=>$_ } @{$data->{service_definitions}};
is_deeply([@{$g{20}}{qw(provisioned allowed remaining)}],[2,20,18],'package quantity multiplies native effective allowance');
$p->{quantity}='';
$p->{cust_svc}=[];
$data=Freeside::Admin::Package::serialize($p);
%g=map { $_->{svcpart}=>$_ } @{$data->{service_definitions}};
is($g{20}{remaining},10,'empty quantity defaults to one');
is(scalar @{$data->{services}},0,'no provisioned instances');
is(scalar @{$data->{service_definitions}},5,'definitions still visible');
$p->{cancel}=123456;
is(Freeside::Admin::Package::serialize($p)->{cancelled},1,'cancelled package flagged');
$p->{part_pkg}=rec(pkg=>'No services',pkg_svc=>[]);
$data=Freeside::Admin::Package::serialize($p);
is_deeply($data->{service_definitions},[],'package with no service associations');
# Package list filtering and ordering, including the calendar-month boundary.
use Time::Local qw(timelocal);
my $now=timelocal(0,0,12,31,7,2026); # August 31 -> February 28
my $cutoff=timelocal(0,0,0,28,1,2026);
is(Freeside::Admin::Package::cancellation_cutoff($now),$cutoff,'six-month cutoff clamps to last day of short month');
is(Freeside::Admin::Package::cancellation_cutoff(timelocal(0,0,12,31,7,2028)),timelocal(0,0,0,29,1,2028),'cutoff handles leap day');
sub test_pkg {
  my ($id,$status,$cancel,$freq,$definition_freq)=@_;
  rec(pkgnum=>$id,status=>$status,cancel=>$cancel,freq=>$freq,part_pkg=>rec(pkg=>'Test',freq=>$definition_freq));
}
my @packages=(
  test_pkg(8,'one-time charge',0,0,1), # per-package override
  test_pkg(4,'cancelled',$cutoff-1,1,1), # too old
  test_pkg(3,'cancelled',$cutoff,1,1), # inclusive
  test_pkg(2,'suspended',0,1,1),
  test_pkg(9,'active',0,1,1),
  test_pkg(1,'active',0,undef,1), # definition frequency fallback
  test_pkg(7,'not yet billed',0,undef,0), # one-time even before billing
  test_pkg(5,'cancelled',$cutoff+1,1,1),
  test_pkg(6,'cancelled',$cutoff+1,0,1), # cancelled one-time
);
my ($visible,$older)=Freeside::Admin::Package::display_packages(0,$now,@packages);
is_deeply([map { $_->pkgnum } @$visible],[1,9,2,3,5,6,7,8],'active, other recurring, recent cancelled, one-time ordering; old cancellation excluded');
is($older,1,'one older cancelled package counted');
($visible,$older)=Freeside::Admin::Package::display_packages(1,$now,@packages);
is_deeply([map { $_->pkgnum } @$visible],[1,9,2,3,4,5,6,7,8],'show older restores cancelled history in correct group');
is($older,1,'older count remains stable with toggle');
($visible,$older)=Freeside::Admin::Package::display_packages(0,$now,test_pkg(4,'cancelled',$cutoff-1,1,1));
is_deeply($visible,[],'only old cancelled packages yields empty list');
is($older,1,'empty visible list still offers older history');
done_testing();
