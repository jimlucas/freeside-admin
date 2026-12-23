use strict;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/../lib";

BEGIN {
  # Never access a live Freeside DB from this unit test.
  for my $module (qw(UID Conf Record cust_main cust_pkg cust_bill cust_pay cust_credit cust_refund cust_event cust_event_fee part_svc part_export payby UI::Web)) {
    (my $path=$module)=~s{::}{/}g;
    $INC{"FS/$path.pm"}=1;
  }
  $INC{'Lingua/EN/Inflect.pm'}=1;
  package Lingua::EN::Inflect;
  sub import {}
  package FS::UID;
  sub import {}
  package FS::Record;
  sub import {}
  package FS::cust_main;
  sub statuses { qw(active suspended cancelled) }
  sub cust_status_sql { 'native_customer_status' }
  sub balance_sql { 'native_balance' }
  sub uncancel_sql { 'native_uncancelled' }
  sub active_sql { 'native_active_customer' }
  package FS::cust_pkg;
  sub status_sql { 'native_package_status' }
  sub active_sql { 'native_active_package' }
  sub suspended_sql { 'native_suspended_package' }
  package FS::cust_bill;
  sub owed_sql { 'native_owed' }
  sub credited_sql { 'native_credited' }
  sub paid_sql { 'native_paid' }
  package FS::cust_pay;
  sub unapplied_sql { 'native_unapplied_payment' }
  package FS::cust_credit;
  sub unapplied_sql { 'native_unapplied_credit' }
  package FS::cust_refund;
  sub unapplied_sql { 'native_unapplied_refund' }
  package FS::cust_event;
  sub join_sql { 'JOIN part_event USING (eventpart) JOIN cust_main ON TRUE' }
  package FS::cust_event_fee;
  sub join_sql { 'JOIN cust_event USING (eventnum) JOIN part_event USING (eventpart) JOIN cust_main ON TRUE' }
  package FS::payby;
  sub payby { qw(CARD CHEK BILL) }
  sub longname { $_[1] }
  package FS::part_svc;
  sub svc_tables { () }
  package FS::part_export;
  sub export_info { {} }
}
use Freeside::Admin::ReportsCatalog;
use Freeside::Admin::Reports;
{ package TestEmployee;
  sub new { my ($c,@r)=@_; bless {rights=>{map {$_=>1} @r}},$c }
  sub access_right { $_[0]{rights}{$_[1]}||0 }
  sub agentnums_sql { my ($s,%o)=@_; ($o{table}||'cust_main').'.agentnum IN (42)' }
  sub saved_search { () }
}
{ package TestConf;
  sub new { my ($c,%v)=@_; bless \%v,$c }
  sub exists { exists $_[0]{$_[1]} }
  sub config { $_[0]{$_[1]} }
}
sub ids {
  my ($u,$c,%opt)=@_;
  return {map { $_->{id}=>$_ } @{Freeside::Admin::ReportsCatalog::catalog($u,$c,%opt)}};
}
my $none=TestEmployee->new;
my $conf=TestConf->new;
is_deeply(ids($none,$conf),{},'No reports granted without rights or features');
my $invoice=TestEmployee->new('List invoices');
my $i=ids($invoice,$conf);
ok($i->{'invoices-open-120'},'Invoice age menu enabled by invoice right');
ok(!$i->{payments}&&!$i->{packages},'Invoice permissions do not imply unrelated permissions');
ok(!Freeside::Admin::Reports::find_entry($none,$conf,'invoices'),'Direct detail authorization denied');
ok(!Freeside::Admin::Reports::run($none,$conf,'invoices',{}),'Direct run authorization denied before SQL');
my $finance=TestEmployee->new('Financial reports','Basic payment and refund reports','Raw SQL');
my $f=ids($finance,$conf);
ok($f->{receivables} && $f->{refunds} && $f->{credits},'Financial categories');
ok(!$f->{'payment-batches'} && !$f->{'tax-vendor'} && !$f->{'payment-history'},'Conditional reports disabled by default');
my $enabled=TestConf->new('batch-enable'=>1,'enable_taxproducts'=>1,'payment-history-report'=>1);
$f=ids($finance,$enabled);
ok($f->{'payment-batches'} && $f->{'tax-vendor'} && $f->{'payment-history'},'Conditional reports enabled');
is(Freeside::Admin::Reports::find_entry($finance,$conf,'raw-sql')->{status},'blocked','Raw SQL explicitly blocked even when granted');
ok(!Freeside::Admin::Reports::run($finance,$conf,'raw-sql',{sql=>'SELECT 1'}),'Raw SQL cannot be executed');
my $receivables=TestEmployee->new('Receivables report');
ok(ids($receivables,$conf)->{receivables},'Receivables-only employees can access aging');
ok(!ids($receivables,$conf)->{credits},'Receivables-only employees cannot access credits');
my $svc=TestEmployee->new('List services','Services: Phone numbers');
my $metadata=[{table=>'svc_phone',name=>'Phone numbers',singular=>'Phone number',sorts=>[['phonenum','by number']]}];
my $svc_ids=ids($svc,$conf,services=>$metadata);
ok($svc_ids->{'services-svc_phone-phonenum'} && $svc_ids->{'phone-availability'},'Dynamic service report catalog');
ok(!$svc_ids->{'services-svc_phone-unlinked'} && !$svc_ids->{'services-svc_phone-advanced'},'Unlinked and advanced service rights required');
my $pkg=TestEmployee->new('List packages');
ok(!ids($pkg,$conf)->{'fcc-477'},'FCC report requires native config');
ok(ids($pkg,TestConf->new('part_pkg-show_fcc_options'=>1))->{'fcc-477'},'FCC report enabled by native config');
my $s=Freeside::Admin::Reports::spec('invoices-open-30',$invoice,$conf);
my $q=Freeside::Admin::Reports::query($s,{agentnum=>17,custnum=>22,page=>2,size=>25,sort=>'owed',direction=>'desc'},$invoice);
like($q->{sql},qr/cust_main\.agentnum IN \(42\)/,'Native scope remains present when an explicit unauthorized agent is requested');
like($q->{sql},qr/\(cust_main\.agentnum\) = \?/,'Agent requested via bind');
like($q->{sql},qr/native_owed\) <> 0/,'Open invoices use native owed calculation');
like($q->{sql},qr/ORDER BY owed DESC NULLS LAST/,'Allowed sorting');
is_deeply($q->{bind},[17,22,26,25],'Bound filters, page limit and offset');
for my $bad ({agentnum=>'1 OR TRUE'},{sort=>'owed; DROP TABLE cust_main'},{direction=>'desc;SELECT 1'},{size=>10000},{date_from=>'2026-02-31'},{date_from=>'2026-12-15',date_to=>'2026-12-14'}) {
  my $ok=eval { Freeside::Admin::Reports::query($s,$bad,$invoice); 1 };
  ok(!$ok && $@ =~ /^REPORT_INPUT:/,'Invalid input rejected before DB execution');
}
my $adv=Freeside::Admin::Reports::spec('invoices-advanced',$invoice,TestConf->new('cust_bill-enable_promised_date'=>1));
ok(grep($_->{key} eq 'promised',@{$adv->{fields}}),'Promised payment date config honored');
my $adv_off=Freeside::Admin::Reports::spec('invoices-advanced',$invoice,$conf);
ok(!grep($_->{key} eq 'promised',@{$adv_off->{fields}}),'Promised payment filter absent when disabled');
my $zip=Freeside::Admin::Reports::spec('zip-distribution',TestEmployee->new('List zip codes'),$conf);
my $z=Freeside::Admin::Reports::query($zip,{status=>'active',column=>'ship',svcdb=>'svc_phone'},$invoice);
like($z->{sql},qr/cust_main\.ship_locationnum/,'Service ZIP selection');
like($z->{sql},qr/native_active_customer/,'ZIP native status filter');
like($z->{sql},qr/cust_main\.agentnum IN \(42\)/,'ZIP report corrects omitted legacy agent scoping');
like($z->{sql},qr/FROM svc_phone JOIN cust_svc/,'ZIP service whitelist');
ok(!eval { Freeside::Admin::Reports::query($zip,{svcdb=>'access_user'},$invoice);1 },'ZIP table injection rejected');
my $payment=Freeside::Admin::Reports::spec('payments-unapplied',$finance,$conf);
my $p=Freeside::Admin::Reports::query($payment,{export=>1},$finance);
like($p->{sql},qr/native_unapplied_payment\) > 0/,'Native unapplied amount filter');
unlike($p->{sql},qr/payinfo|paymask|session_id|order_number/,'Sensitive payment fields excluded from report SQL');
is_deeply([@{$p->{bind}}[-2,-1]],[10001,0],'Export capped at 10,001 sentinel rows');
my $from=Freeside::Admin::Reports::iso_date('2026-12-20',0);
my $end=Freeside::Admin::Reports::iso_date('2026-12-20',1);
ok($end>$from,'Inclusive end date converted to following local midnight');
for my $id (qw(payment-application credit-application package-discounts discount-detail)) {
  is(Freeside::Admin::Reports::find_entry($finance,$conf,$id)->{status},'native',"$id is native");
  ok(!Freeside::Admin::Reports::find_entry($none,$conf,$id),"$id denied without financial rights");
  my $spec=Freeside::Admin::Reports::spec($id,$finance,$conf);
  my $query=Freeside::Admin::Reports::query($spec,{agentnum=>17},$finance);
  like($query->{sql},qr/cust_main\.agentnum IN \(42\)/,"$id retains scope");
  is($query->{bind}[0],17,"$id binds selected agent");
  unlike($query->{sql},qr/payinfo|paymask|session_id/,"$id never selects payment instruments");
}
for my $id (qw(payment-application credit-application)) {
  my $spec=Freeside::Admin::Reports::spec($id,$finance,TestConf->new('enable_taxclasses'=>1));
  my $query=Freeside::Admin::Reports::query($spec,{line_type=>'tax',taxclass=>'example'},$finance);
  like($query->{sql},qr/part_pkg\.taxclass AS taxclass/,'Native tax-class setting adds column');
  is_deeply($query->{totals},['applied'],'Only applied amount totaled across allocation rows');
  like($query->{sql},qr/cust_(?:pay|credit)\.custnum=cust_main\.custnum/,'Transaction and invoice owners must match');
  is_deeply([@{$query->{bind}}[0,1]],['tax','example'],'Tax filters bound');
  my $off=Freeside::Admin::Reports::query(Freeside::Admin::Reports::spec($id,$finance,$conf),{},$finance);
  unlike($off->{sql},qr/part_pkg\.taxclass/,'Tax class absent when unset');
}
my $expired=Freeside::Admin::Reports::query(Freeside::Admin::Reports::spec('package-discounts',$finance,$conf),{status=>'expired'},$finance);
like($expired->{sql},qr/WHERE \(cust_main\.agentnum IN \(42\)\) AND \(\(CASE WHEN/,'Expired-discount filter cannot escape scope');
is($expired->{bind}[0],'expired','Discount status bound');
my $config=TestEmployee->new('Configuration');
is(Freeside::Admin::Reports::find_entry($config,$conf,'inventory-agent')->{status},'native','Inventory enabled for Configuration right');
ok(!Freeside::Admin::Reports::find_entry($finance,$conf,'inventory-agent'),'Inventory denied to financial-only user');
my $inventory=Freeside::Admin::Reports::query(Freeside::Admin::Reports::spec('inventory-agent',$config,$conf),{agentnum=>17},$config);
like($inventory->{sql},qr/agent\.agentnum IN \(42\)/,'Inventory agent scope enforced');
like($inventory->{sql},qr/inventory_item\.agentnum=agent\.agentnum/,'Global inventory excluded');
like($inventory->{sql},qr/COUNT\(inventory_item\.itemnum\)/,'Counts omit empty outer join rows');
my $rating=TestEmployee->new('List rating data');
is(Freeside::Admin::Reports::find_entry($rating,$conf,'credit-limit')->{status},'native','Credit incidents enabled for rating right');
ok(!Freeside::Admin::Reports::find_entry($none,$conf,'credit-limit'),'Credit incidents denied without right');
my $limit=Freeside::Admin::Reports::query(Freeside::Admin::Reports::spec('credit-limit',$rating,$conf),{custnum=>17},$rating);
like($limit->{sql},qr/cust_main\.agentnum IN \(42\)/,'Credit limit incidents scoped even for explicit customer');
my $tree=Freeside::Admin::ReportsCatalog::navigation([
  {category=>'Financial / Sales',id=>'sales',title=>'Sales Report',status=>'pending'},
  {category=>'Customers',id=>'customers-advanced',title=>'Advanced customer reports',status=>'related',route=>'advanced-customers'},
  {category=>'Financial / Sales',id=>'sales-daily',title=>'Daily Sales',status=>'native'},
  {category=>'SQL Query',id=>'raw-sql',title=>'SQL Query',status=>'blocked'},
]);
is($tree->{label},'Reports','Shared navigation root');
is_deeply([map {$_->{label}} @{$tree->{children}}],['Financial','Customers','SQL Query'],'Category order and repeated paths');
is_deeply([map {$_->{url}} @{$tree->{children}[0]{children}[0]{children}}],['#reports/sales','#reports/sales-daily'],'Nested report routes');
is($tree->{children}[1]{children}[0]{url},'#advanced-customers','Related route preserved');
is($tree->{children}[2]{status},'blocked','Blocked status preserved');
ok(!Freeside::Admin::ReportsCatalog::navigation([]),'Empty catalog omitted');
done_testing;
