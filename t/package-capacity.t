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
# Native display preferences and location resolution.
{ package TestEmployee;
  sub new { bless {value=>$_[1]},$_[0] }
  sub option { die 'wrong preference' unless $_[1] eq 'show_pkgnum'; $_[0]->{value} }
}
{ package TestConf;
  sub new { bless {value=>$_[1]},$_[0] }
  sub exists { die 'wrong configuration' unless $_[1] eq 'cust_pkg-group_by_location'; $_[0]->{value} }
}
for my $show (0,1) {
  for my $group (0,1) {
    is_deeply(Freeside::Admin::Package::display_preferences(TestEmployee->new($show),TestConf->new($group)),
      {show_pkgnum=>$show,group_by_location=>$group},"native preferences: show=$show group=$group");
  }
}
is_deeply(Freeside::Admin::Package::display_preferences(TestEmployee->new(undef),TestConf->new(undef)),
  {show_pkgnum=>0,group_by_location=>0},'unset preferences default off');
my $ship={locationnum=>100,address1=>'Default service'};
my $bill={locationnum=>200,address1=>'Billing'};
my $other={locationnum=>300,address1=>'Other service',disabled=>1};
my %locations=(100=>$ship,200=>$bill,300=>$other);
is_deeply(Freeside::Admin::Package::display_location(300,\%locations,100,200),
  {locationnum=>300,location=>$other,location_source=>'assigned'},'assigned location takes precedence, including disabled locations');
is_deeply(Freeside::Admin::Package::display_location(0,\%locations,100,200),
  {locationnum=>0,location=>$ship,location_source=>'default_service'},'unassigned falls back to owned service address');
is_deeply(Freeside::Admin::Package::display_location(undef,\%locations,999,200),
  {locationnum=>0,location=>undef,location_source=>'unassigned'},'no billing fallback when no owned default service address');
is_deeply(Freeside::Admin::Package::display_location(999,\%locations,100,200),
  {locationnum=>999,location=>undef,location_source=>'unavailable'},'dangling or foreign location is not substituted or exposed');
is_deeply(Freeside::Admin::Package::display_location(0,{},100,200),
  {locationnum=>0,location=>undef,location_source=>'unassigned'},'missing owned addresses safely handled');
# Grouped location header: all non-cancelled packages (including suspended
# and unbilled) and primary addresses protect a location, even if not shown.
my $protected=Freeside::Admin::Package::protected_locations(1,2,
  rec(locationnum=>3,cancel=>0,status=>'active'),
  rec(locationnum=>4,cancel=>0,status=>'suspended'),
  rec(locationnum=>5,cancel=>0,status=>'not yet billed'),
  rec(locationnum=>6,cancel=>123456,status=>'cancelled'),
  rec(locationnum=>0,cancel=>0));
is_deeply($protected,{1=>1,2=>1,3=>1,4=>1,5=>1},'primary and all non-cancelled package addresses protected');
{ package TestHeaderLocation;
  sub new { my ($class,%f)=@_; bless \%f,$class }
  sub locationnum { $_[0]->{id} }
  sub locationname { $_[0]->{manual} }
  sub disabled { $_[0]->{disabled} }
  sub label_prefix { my ($self,%opt)=@_; die 'missing native customer context' unless $opt{cust_main}; $self->{prefix} }
  sub location_label { my ($self,%opt)=@_; die 'wrong native address options' unless $opt{no_prefix} && $opt{join_string} eq ', '; $self->{address} }
}
my $loc=TestHeaderLocation->new(id=>6,manual=>'SITE-42',prefix=>'SITE-42',address=>"123 Test Street,\nJohnstown PA 15902",disabled=>0);
my $header=Freeside::Admin::Package::location_header($loc,rec(),1,$protected);
is_deeply($header,{header_label=>'SITE-42: 123 Test Street, Johnstown PA 15902',can_edit_location=>1,can_disable_location=>1},'manual prefix not duplicated; address single line; cancelled-only location eligible');
$loc->{prefix}='';
is(Freeside::Admin::Package::location_header($loc,rec(),1,$protected)->{header_label},'SITE-42: 123 Test Street, Johnstown PA 15902','manual ID remains visible even with native prefix off');
$loc->{prefix}='USPAAG00006';
is(Freeside::Admin::Package::location_header($loc,rec(),1,$protected)->{header_label},'USPAAG00006 · SITE-42: 123 Test Street, Johnstown PA 15902','distinct configured generated prefix and custom ID both retained');
$loc->{manual}='0';$loc->{prefix}='';
is(Freeside::Admin::Package::location_header($loc,rec(),1,$protected)->{header_label},'0: 123 Test Street, Johnstown PA 15902','defined zero site ID retained');
$loc->{manual}='';
is(Freeside::Admin::Package::location_header($loc,rec(),1,$protected)->{header_label},'123 Test Street, Johnstown PA 15902','unlabelled address has no colon prefix');
for my $id (1,2,3,4,5) {
  $loc->{id}=$id;
  $header=Freeside::Admin::Package::location_header($loc,rec(),1,$protected);
  is_deeply([@$header{qw(can_edit_location can_disable_location)}],[1,0],"protected location $id can edit but not disable");
}
$loc->{id}=6;
$header=Freeside::Admin::Package::location_header($loc,rec(),0,$protected);
is_deeply([@$header{qw(can_edit_location can_disable_location)}],[0,0],'no Change customer package right hides both actions');
$loc->{disabled}=1;
$header=Freeside::Admin::Package::location_header($loc,rec(),1,$protected);
is_deeply([@$header{qw(can_edit_location can_disable_location)}],[0,0],'already disabled location hides both actions');
# Only service addresses, including the default even without a package.
is_deeply(Freeside::Admin::Package::service_location_ids(100,
  rec(locationnum=>300),rec(locationnum=>300),rec(locationnum=>400),rec(locationnum=>0)),
  {100=>1,300=>1,400=>1},'default and distinct package locations only; billing-only addresses omitted');
is_deeply(Freeside::Admin::Package::service_location_ids(100),{100=>1},'default service location included without packages');
is_deeply(Freeside::Admin::Package::service_location_ids(0),{},'no artificial service location if no default or packages');
is_deeply(Freeside::Admin::Package::service_location_ids(100,rec(locationnum=>200)),{100=>1,200=>1},'shared billing and service location retained through package association');
is_deeply(Freeside::Admin::Package::display_location(0,\%locations,0),
  {locationnum=>0,location=>undef,location_source=>'unassigned'},'billing only customer does not substitute billing address');
# Date and lifecycle controls follow legacy status/package conditions.
{ package TimelineRecord;
  our @ISA=('TestRecord');
  sub option { $_[0]->{options}{$_[1]} }
  sub pkg_comment { $_[0]->{pkg} }
}
{ package TimelineEmployee;
  sub new { my ($class,@rights)=@_; bless {rights=>{map { $_=>1 } @rights}},$class }
  sub access_right { $_[0]->{rights}{$_[1]} }
  sub option { $_[0]->{options}{$_[1]} }
}
{ package TimelineConf;
  sub new { bless {value=>$_[1]},$_[0] }
  sub exists { die 'wrong setting' unless $_[1] eq 'cust_pkg-display_times'; $_[0]->{value} }
}
my $emp=TimelineEmployee->new('Suspend customer package','Suspend customer package later','Delay suspension events','Cancel customer package immediately','Cancel customer package later','Change customer package','Edit customer package dates','Customize customer package','Modify one-time charge');
my $none=TimelineEmployee->new();
is(Freeside::Admin::Package::display_times($emp,TimelineConf->new(0)),0,'timestamps off by default');
is(Freeside::Admin::Package::display_times($emp,TimelineConf->new(1)),1,'global timestamps enabled');
$emp->{options}{'cust_pkg-display_times'}=1;
is(Freeside::Admin::Package::display_times($emp,TimelineConf->new(0)),1,'employee timestamps enabled');
my $plan=TimelineRecord->new(pkg=>'Recurring',freq=>1,is_prepaid=>0,options=>{});
my $tp=TimelineRecord->new(pkgnum=>101,part_pkg=>$plan,order_date=>100,setup=>200,last_bill=>300,bill=>400,status=>'active',options=>{});
my $actions=Freeside::Admin::Package::package_controls($tp,$emp,0);
is_deeply($actions->{lifecycle_actions},['Suspend now','Suspend later','Delay suspend','Cancel now','Cancel later'],'active recurring package has all five actions');
is_deeply($actions->{management_actions},['Change package','Edit dates','Customize'],'management action rights');
is_deeply(Freeside::Admin::Package::package_controls($tp,$none,0),{lifecycle_actions=>[],management_actions=>[]},'no rights hides all controls');
$tp->{dundate}=500;
is(Freeside::Admin::Package::package_controls($tp,$emp,0)->{lifecycle_actions}[2],'Edit suspension delay','existing delay uses legacy label');
$tp->{dundate}=0;
$tp->{setup}=0;
is(scalar @{Freeside::Admin::Package::package_controls($tp,$emp,0)->{lifecycle_actions}},5,'unbilled recurring legacy permits suspension');
$tp->{setup}=200;
$tp->{susp}=250;
is_deeply(Freeside::Admin::Package::package_controls($tp,$emp,0)->{lifecycle_actions},['Cancel now'],'suspended package only requested cancel now');
$tp->{change_to_pkgnum}=102;
is_deeply(Freeside::Admin::Package::package_controls($tp,$emp,0)->{lifecycle_actions},[],'pending change suppresses cancellation on suspended package');
$tp->{susp}=0;
is_deeply(Freeside::Admin::Package::package_controls($tp,$emp,0)->{lifecycle_actions},['Suspend now','Suspend later','Delay suspend'],'pending change suppresses cancellation only');
$tp->{change_to_pkgnum}=0;
is_deeply(Freeside::Admin::Package::package_controls($tp,$emp,1)->{management_actions},[],'future change target no management actions');
is_deeply(Freeside::Admin::Package::package_controls($tp,$emp,1)->{lifecycle_actions},['Suspend now','Suspend later','Delay suspend'],'future change target no cancellation');
$tp->{main_pkgnum}=99;
is_deeply(Freeside::Admin::Package::package_controls($tp,$emp,0),{lifecycle_actions=>[],management_actions=>['Edit dates']},'supplemental package only edit dates');
$tp->{main_pkgnum}=0;
$tp->{cancel}=500;
is_deeply(Freeside::Admin::Package::package_controls($tp,$emp,0),{lifecycle_actions=>[],management_actions=>[]},'cancelled recurring no controls');
$tp->{cancel}=0;
$plan->{freq}=0;
is_deeply(Freeside::Admin::Package::package_controls($tp,$emp,0),{lifecycle_actions=>[],management_actions=>['Modify one-time charge']},'billed one-time only modify');
$tp->{setup}=0;
is_deeply(Freeside::Admin::Package::package_controls($tp,$emp,0)->{lifecycle_actions},['Cancel now'],'unbilled one-time only cancel now');
$tp->{setup}=200;$plan->{freq}=1;
is_deeply(Freeside::Admin::Package::package_dates($tp),{order=>100,setup=>200,last_bill=>300,next_bill=>400,prepaid=>0},'native four dates');
$tp->{susp}=350;
is(Freeside::Admin::Package::package_dates($tp)->{next_bill},0,'suspended not billed no next bill');
$plan->{options}{suspend_bill}=1;
is(Freeside::Admin::Package::package_dates($tp)->{next_bill},400,'suspended billed next bill');
$tp->{options}{no_suspend_bill}=1;
is(Freeside::Admin::Package::package_dates($tp)->{next_bill},0,'package override suppresses suspended billing');
$tp->{options}{suspend_bill}=1;
is(Freeside::Admin::Package::package_dates($tp)->{next_bill},400,'package suspend_bill takes priority');
$tp->{cancel}=500;
is(Freeside::Admin::Package::package_dates($tp)->{next_bill},0,'cancelled no next bill');
$tp->{cancel}=0;$tp->{susp}=0;$plan->{is_prepaid}=1;
is(Freeside::Admin::Package::package_dates($tp)->{prepaid},1,'prepaid labels flagged');
my $prev=TimelineRecord->new(pkgnum=>100,part_pkg=>$plan,status=>'cancelled',cancel=>100,change_pkgnum=>99,options=>{});
my $prev2=TimelineRecord->new(pkgnum=>99,part_pkg=>$plan,status=>'cancelled',cancel=>50,change_pkgnum=>101,options=>{});
$tp->{change_pkgnum}=100;$tp->{change_date}=150;
my $hist=Freeside::Admin::Package::package_history($tp,{100=>$prev,99=>$prev2,101=>$tp});
is($hist->{change_date},150,'package change date');
is_deeply([map {$_->{id}} @{$hist->{history}}],[100,99],'scoped predecessor chain and cycle protection');
is($hist->{history}[0]{name},'Recurring','native predecessor label');
is_deeply(Freeside::Admin::Package::package_history($tp,{})->{history},[],'unscoped predecessor never exposed');
# The displayed date belongs to the successor transition, not the older
# package's original setup/cancellation dates or a later edit.
$prev->{change_date}=125;
my @calls;
$hist=Freeside::Admin::Package::package_history($tp,{100=>$prev,99=>$prev2,101=>$tp},sub {
  my ($current,$old,$changed)=@_;
  push @calls,[$current->pkgnum,$old->pkgnum,$changed];
  return $current->pkgnum==101?'jane':undef;
});
is_deeply(\@calls,[[101,100,150],[100,99,125]],'audit callback receives correct successor and transition date');
is_deeply($hist->{history},[
  {id=>100,name=>'Recurring',change_date=>150,changed_by=>'jane'},
  {id=>99,name=>'Recurring',change_date=>125,changed_by=>''},
],'history includes exactly transition date, actor and predecessor identity');
{ package TestAuditDB;
  sub new { bless {user=>$_[1]},$_[0] }
  sub selectrow_array {
    my ($self,$sql,$attr,@bind)=@_;
    $self->{sql}=$sql;$self->{bind}=\@bind;
    return $self->{user};
  }
}
my $audit=TestAuditDB->new('audit-user');
is(Freeside::Admin::Package::change_actor($audit,42,101,100,150),'audit-user','native audit username returned');
is_deeply($audit->{bind},[42,101,100,150],'audit query parameterizes scoped customer and transition');
like($audit->{sql},qr/prior_action='replace_old'/,'scheduled changes require preceding before-state');
like($audit->{sql},qr/prior_date IS DISTINCT FROM change_date/,'unrelated later updates excluded');
is(Freeside::Admin::Package::change_actor(TestAuditDB->new(undef),42,101,100,150),undef,'missing audit evidence remains unknown');
done_testing();
