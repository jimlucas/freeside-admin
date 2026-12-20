package Freeside::Admin::Reports;
use strict;
use warnings;
use utf8;
use Time::Local qw(timelocal);
use FS::UID qw(dbh);
use FS::Conf;
use FS::payby;
use Lingua::EN::Inflect qw(PL);
use FS::Record qw(qsearchs);
use FS::cust_main;
use FS::cust_pkg;
use FS::cust_bill;
use FS::cust_pay;
use FS::cust_credit;
use FS::cust_refund;
use FS::cust_event;
use FS::cust_event_fee;
use FS::part_svc;
use FS::part_export;
use Freeside::Admin::ReportsCatalog;

# Fields are server-defined. No request parameter becomes an SQL identifier,
# method name, SQL expression, model class, path or authorization setting.
sub field {
  my ($key,$label,$type,$expr,$options,$default)=@_;
  return {key=>$key,label=>$label,type=>$type,expr=>$expr,options=>$options,default=>$default};
}
sub col { [@_] } # key, label, type, trusted expression
sub customer_cols {
  (col('custnum','Customer #','customer','cust_main.custnum'),
   col('customer','Customer','text',q{CASE WHEN COALESCE(cust_main.company,'') <> '' THEN cust_main.company || ' (' || cust_main.last || ', ' || cust_main.first || ')' ELSE cust_main.last || ', ' || cust_main.first END}))
}
sub agent_field { field('agentnum','Agent','agent','cust_main.agentnum') }
sub cust_field { field('custnum','Customer number','integer','cust_main.custnum') }
sub date_field { field($_[0]||'date',$_[1]||'Date','dates',$_[2]||'_date') }
sub amount_field { field($_[0]||'amount',$_[1]||'Amount','amount',$_[2]) }
sub statuses { [['','All statuses'],map { [$_,$_] } sort(FS::cust_main->statuses)] }
sub package_statuses { [map { [$_,$_||'All statuses'] } ('','active','not yet billed','on hold','suspended','cancelled','one-time charge')] }
sub paytypes { [['','All methods'],map { [$_,FS::payby->longname($_)] } FS::payby->payby] }
sub spec {
  my ($id,$u,$conf)=@_;
  my $scope=$u->agentnums_sql(table=>'cust_main');
  my @cust=customer_cols();
  my @base=(agent_field(),cust_field());
  if ($id =~ /^customers-(number|last|company|referrals|usps)$/) {
    my $mode=$1;
    my @where=($scope);
    push @where,'EXISTS (SELECT 1 FROM cust_main referred WHERE referred.referral_custnum=cust_main.custnum AND '.$u->agentnums_sql(table=>'referred').')' if $mode eq 'referrals';
    # Preserve the source branch's USPS matching criteria.
    push @where,q{cust_main.country = 'US' AND (length(cust_main.zip) < 9 OR upper(cust_main.address1) != cust_main.address1 OR upper(cust_main.city) != cust_main.city)} if $mode eq 'usps';
    return {from=>'cust_main',where=>\@where,cols=>[@cust,col('status','Status','text',FS::cust_main->cust_status_sql),col('balance','Balance','money',FS::cust_main->balance_sql),col('last','Last name','text','cust_main.last'),col('company','Company','text','cust_main.company'),($conf->exists('cust_main-default_agent_custid')?col('agent_custid','Agent customer ID','text','cust_main.agent_custid'):())],fields=>[@base,field('include_cancelled','Include cancelled customers','checkbox',undef,undef,$conf->exists('hidecancelledcustomers')?0:1)],order=>$mode eq 'last'?'LOWER(last),custnum':$mode eq 'company'?'LOWER(company),LOWER(last),custnum':$conf->exists('cust_main-default_agent_custid')?q{CASE WHEN agent_custid ~ '^[0-9]{1,18}$' THEN CAST(agent_custid AS bigint) ELSE custnum END,custnum}:'custnum',note=>'Customer listing and balance; no customer records are modified.'};
  }
  if ($id =~ /\A(?:sales-monthly|sales-daily|customer-signup)\z/) {
    return {kind=>'graph',fields=>[agent_field(),
      field('from','From','date',undef),field('to','Through','date',undef),
      field('customer_class','Customer class #','integer',undef),
      field('refnum','Advertising source #','integer',undef),
      ($id =~ /^sales-/ ? field('exclude_discount','Exclude discounts from total sales','checkbox',undef,undef,1) : ()),
      ($id eq 'sales-monthly' ? field('rolling','Show rolling 12 month totals','checkbox',undef,undef,0) : ()),
      ($id eq 'customer-signup' ? field('pkg_classnum','Package class #','integer',undef) : ())],
      note=>'Native Freeside period totals. Monthly reports include whole selected months; date ranges are bounded to protect the reporting database.'};
  }
  if ($id eq 'receivables') {
    return {kind=>'aging',from=>'cust_main',where=>[$scope],cols=>[@cust],fields=>[
      @base,field('cust_status','Customer status','select',FS::cust_main->cust_status_sql,statuses()),
      field('customer_class','Customer class #','integer','cust_main.classnum'),
      field('as_of','At end of date','date',undef),field('days','Minimum balance age (days)','integer',undef,undef,0),
      field('negative','Include credit balances','checkbox',undef,undef,0),
      field('all_customers','Include all customers','checkbox',undef,undef,0)],
      note=>'Aging uses the native date-sensitive balance calculation and legacy 0–30, 30–60, 60–90, and 90+ day buckets. Payment processing and emailing customers are excluded.'};
  }
  if ($id eq 'zip-distribution') {
    return {kind=>'zip',fields=>[agent_field(),field('column','Address','select',undef,[['bill','Billing ZIP'],['ship','Service ZIP']],'bill'),field('ignore_plus4','Ignore +4 for US ZIP codes','checkbox',undef,undef,1),field('status','Customer status','select',undef,[['','All'],['prospect','Prospect'],['uncancel','All except cancelled'],['active','Active'],['susp','Suspended'],['cancel','Cancelled']],'uncancel'),
      field('svcdb','Provisioned service type','select',undef,[['','Any'],map {[$_,$_]} qw(svc_acct svc_broadband svc_domain svc_external svc_forward svc_pbx svc_phone svc_www)])]};
  }
  if ($id =~ /^invoices(?:-open-(0|15|30|60|90|120)|-advanced)?$/) {
    my $age=$1; my $advanced=$id eq 'invoices-advanced';
    my @fields=(@base,date_field('date','Invoice date','cust_bill._date'));
    my @where=($scope);
    # Use native invoice owed/credited/paid SQL, from the same models as the
    # legacy invoice report; aggregate values are calculated over ALL matches.
    my $owed=FS::cust_bill->owed_sql;
    my $credited=FS::cust_bill->credited_sql;
    my $paid=FS::cust_bill->paid_sql;
    push @where,"($owed) <> 0" if defined $age;
    push @where,'cust_bill._date < '.(time-86400*$age) if $age;
    if ($advanced) {
      push @fields,field('cust_status','Customer status','select',FS::cust_main->cust_status_sql,statuses()),
        field('customer_class','Customer class number','integer','cust_main.classnum'),
        field('payby','Payment method','select','cust_main.payby',paytypes()),
        amount_field('charged','Charged','cust_bill.charged'),amount_field('owed','Owed',$owed),
        field('open','Show only open invoices','checkbox',"$owed",undef,1);
      push @fields,field('promised','Promised payment date','select',undef,[['','All'],['none','None'],['past','In the past'],['future','In the future']]) if $conf->exists('cust_bill-enable_promised_date');
    }
    return {from=>'cust_bill JOIN cust_main ON cust_bill.custnum=cust_main.custnum',where=>\@where,fields=>\@fields,cols=>[col('invnum','Invoice #','integer','cust_bill.invnum'),@cust,col('date','Invoice date','date','cust_bill._date'),col('charged','Invoiced','money','cust_bill.charged'),col('credited','Credited','money',$credited),col('paid','Paid','money',$paid),col('owed','Owed','money',$owed)],order=>'date,invnum',totals=>[qw(charged credited paid owed)],note=>$advanced?'Initial native filters; legacy gross/discount and most-recent-per-customer options are not yet ported.':''};
  }
  if ($id eq 'invoices-void') {
    return {from=>'cust_bill_void JOIN cust_main USING (custnum)',where=>[$scope],fields=>[@base,date_field('date','Invoice date','cust_bill_void._date'),date_field('void_date','Void date','cust_bill_void.void_date'),amount_field('amount','Charged','cust_bill_void.charged'),field('void_usernum','Voided by employee #','integer','cust_bill_void.void_usernum')],cols=>[col('invnum','Invoice #','integer','cust_bill_void.invnum'),@cust,col('date','Invoice date','date','cust_bill_void._date'),col('charged','Charged','money','cust_bill_void.charged'),col('void_date','Void date','date','cust_bill_void.void_date'),col('reason','Reason','text','cust_bill_void.reason')],order=>'date,invnum',totals=>['charged']};
  }
  if ($id eq 'invoice-lines') {
    return {from=>'cust_bill_pkg JOIN cust_bill USING (invnum) JOIN cust_main ON cust_main.custnum=cust_bill.custnum LEFT JOIN cust_pkg ON cust_pkg.pkgnum=cust_bill_pkg.pkgnum AND cust_pkg.custnum=cust_bill.custnum LEFT JOIN part_pkg ON part_pkg.pkgpart=COALESCE(cust_bill_pkg.pkgpart_override,cust_pkg.pkgpart)',where=>[$scope],fields=>[@base,date_field('date','Invoice date','cust_bill._date'),field('invnum','Invoice number','integer','cust_bill.invnum'),field('pkgpart','Package definition #','integer','part_pkg.pkgpart')],cols=>[col('line','Line #','integer','cust_bill_pkg.billpkgnum'),col('invnum','Invoice #','integer','cust_bill.invnum'),@cust,col('date','Invoice date','date','cust_bill._date'),col('description','Item','text',q{COALESCE(NULLIF(cust_bill_pkg.itemdesc,''),part_pkg.pkg,'')}),col('setup','Setup','money','cust_bill_pkg.setup'),col('recur','Recurring','money','cust_bill_pkg.recur')],order=>'date,line',totals=>[qw(setup recur)],note=>'Initial line-item detail; legacy taxation, class, referral and usage filter variants are not yet ported.'};
  }
  if ($id =~ /^(payments|credits|refunds)(?:-(pending|void|unapplied))?$/) {
    my ($kind,$mode)=($1,$2||'');
    my %base_table=(payments=>'cust_pay',credits=>'cust_credit',refunds=>'cust_refund');
    my %key=(payments=>'paynum',credits=>'crednum',refunds=>'refundnum');
    my %amt=(payments=>'paid',credits=>'amount',refunds=>'refund');
    my $table=$base_table{$kind}.($mode eq 'void'?'_void':$mode eq 'pending'?'_pending':'');
    my $pk=$mode eq 'pending'?'paypendingnum':$key{$kind};
    my $amount="$table.$amt{$kind}";
    my @where=($scope);
    my @fields=(@base,date_field('date','Transaction date',"$table._date"),amount_field('amount','Amount',$amount));
    my @cols=(col('record','Record #','integer',"$table.$pk"),@cust,col('date','Date','date',"$table._date"),col('amount','Amount','money',$amount));
    my @totals=('amount');
    if ($kind ne 'credits') {
      push @fields,field('payby','Payment method','select',"$table.payby",paytypes());
      push @cols,col('payby','Method','text',"$table.payby");
    }
    if ($mode ne 'pending') {
      push @fields,field('usernum','Employee #','integer',"$table.usernum");
    }
    if ($mode eq 'pending') {
      push @where,"$table.status <> 'done'";
      push @cols,col('status','Status','text',"$table.status");
    } elsif ($mode eq 'void') {
      push @fields,date_field('void_date','Void date',"$table.void_date"),field('void_usernum','Voided by employee #','integer',"$table.void_usernum");
      push @cols,col('void_date','Void date','date',"$table.void_date");
    } elsif ($mode eq 'unapplied') {
      my $class='FS::'.$base_table{$kind};
      my $expr=$class->unapplied_sql;
      push @where,"($expr) > 0";
      push @cols,col('unapplied','Unapplied','money',$expr);
      push @totals,'unapplied';
    }
    # Deliberately never select payinfo, paymask, gateways, authorization
    # codes, bank/account data or session IDs into the JSON report API.
    return {from=>"$table JOIN cust_main ON $table.custnum=cust_main.custnum",where=>\@where,fields=>\@fields,cols=>\@cols,order=>'date,record',totals=>\@totals,note=>'Payment instrument numbers and processor details are intentionally omitted. Legacy grouping, reason and batch filters are not yet ported.'};
  }
  if ($id =~ /^(packages|packages-advanced|packages-suspended|packages-unconfigured|package-contracts)$/) {
    my @where=($scope);
    my @fields=(@base,field('pkgpart','Package definition #','integer','cust_pkg.pkgpart'),field('classnum','Package class #','integer','part_pkg.classnum'));
    push @fields,field('status','Package status','select',undef,package_statuses()) unless $id eq 'packages-suspended';
    push @where,FS::cust_pkg->suspended_sql if $id eq 'packages-suspended';
    push @where,'EXISTS (SELECT 1 FROM pkg_svc WHERE pkg_svc.pkgpart=cust_pkg.pkgpart AND pkg_svc.quantity > (SELECT COUNT(*) FROM cust_svc WHERE cust_svc.pkgnum=cust_pkg.pkgnum AND cust_svc.svcpart=pkg_svc.svcpart))' if $id eq 'packages-unconfigured';
    push @where,'cust_pkg.contract_end IS NOT NULL AND cust_pkg.contract_end > 0 AND cust_pkg.cancel IS NULL' if $id eq 'package-contracts';
    if ($id eq 'packages-advanced') {
      push @fields,field('cust_status','Customer status','select',FS::cust_main->cust_status_sql,statuses());
      for my $date ([setup=>'Setup'],[last_bill=>'Last bill'],[bill=>'Next bill'],[adjourn=>'Adjourn'],[susp=>'Suspension'],[expire=>'Expiration'],[contract_end=>'Contract end'],[change_date=>'Change'],[cancel=>'Cancellation']) { push @fields,date_field($date->[0],$date->[1],"cust_pkg.$date->[0]") }
    } elsif ($id eq 'package-contracts') { push @fields,date_field('contract_end','Contract end','cust_pkg.contract_end') }
    return {from=>'cust_pkg JOIN cust_main ON cust_pkg.custnum=cust_main.custnum JOIN part_pkg ON cust_pkg.pkgpart=part_pkg.pkgpart',where=>\@where,fields=>\@fields,cols=>[col('pkgnum','Package #','integer','cust_pkg.pkgnum'),@cust,col('package','Package','text','part_pkg.pkg'),col('status','Status','text',FS::cust_pkg->status_sql),col('quantity','Quantity','integer','cust_pkg.quantity'),col('setup','Setup','date','cust_pkg.setup'),col('last_bill','Last bill','date','cust_pkg.last_bill'),col('bill','Next bill','date','cust_pkg.bill'),col('contract_end','Contract end','date','cust_pkg.contract_end'),col('cancel','Cancelled','date','cust_pkg.cancel')],order=>$id eq 'package-contracts'?'contract_end,pkgnum':'pkgnum',note=>$id eq 'packages-advanced'?'Initial native package filters; legacy sales, FCC, report-option and location-specific filters are not yet ported.':''};
  }
  if ($id eq 'unprovisioned-services') {
    # Match the legacy report's definition-level comparison, not the
    # workspace's newer capacity display (which scales package quantity).
    my $count='(SELECT COUNT(*) FROM cust_svc WHERE cust_svc.pkgnum=cust_pkg.pkgnum AND cust_svc.svcpart=pkg_svc.svcpart)';
    return {from=>'cust_pkg JOIN cust_main ON cust_pkg.custnum=cust_main.custnum JOIN part_pkg ON part_pkg.pkgpart=cust_pkg.pkgpart JOIN pkg_svc ON pkg_svc.pkgpart=cust_pkg.pkgpart JOIN part_svc ON part_svc.svcpart=pkg_svc.svcpart',where=>[$scope,'cust_pkg.cancel IS NULL','pkg_svc.quantity > 0',"pkg_svc.quantity > $count"],fields=>[@base,field('svcpart','Service definition #','integer','part_svc.svcpart')],cols=>[@cust,col('pkgnum','Package #','integer','cust_pkg.pkgnum'),col('package','Package','text','part_pkg.pkg'),col('svcpart','Service definition #','integer','part_svc.svcpart'),col('service','Service','text','part_svc.svc'),col('allowed','Configured','integer','pkg_svc.quantity'),col('provisioned','Provisioned','integer',$count),col('remaining','Unprovisioned','integer',"pkg_svc.quantity - $count")],order=>'pkgnum,svcpart'};
  }
  if ($id =~ /^services-(svc_\w+)-(\w+)$/ && $2 ne 'advanced' && $2 ne 'unlinked') {
    my ($table,$sort)=($1,$2);
    # Run only for the exact catalog-generated sort entries. Avoid any
    # columns that are not native sort fields, even on custom service types.
    my ($svc)=grep { $_->{table} eq $table } @{service_info()};
    return unless $svc && grep { $_->[0] eq $sort } @{$svc->{sorts}};
    my ($s)=grep { $_->[0] eq $sort } @{$svc->{sorts}};
    return unless $sort =~ /\A(?:svcnum|username|uid|seconds|last_login|domain|acctnum|serialnum|mac_addr|phonenum|oltnum|id|serviceid)\z/;
    my @cols=(col('svcnum','Service #','integer','cust_svc.svcnum'),@cust,col('pkgnum','Package #','integer','cust_pkg.pkgnum'),col('service','Service definition','text','part_svc.svc'));
    push @cols,col('sort_value',$s->[1],'text',"$table.$sort") unless $sort eq 'svcnum';
    return {from=>"$table JOIN cust_svc ON cust_svc.svcnum=$table.svcnum JOIN part_svc ON part_svc.svcpart=cust_svc.svcpart JOIN cust_pkg ON cust_pkg.pkgnum=cust_svc.pkgnum JOIN cust_main ON cust_main.custnum=cust_pkg.custnum",where=>[$scope],cols=>\@cols,fields=>[@base,field('svcpart','Service definition #','integer','part_svc.svcpart')],order=>$sort eq 'svcnum'?'svcnum':'sort_value,svcnum',note=>'Linked services only; sensitive or non-sort service attributes are not exported.'};
  }
  if ($id eq 'billing-events' || $id eq 'billing-event-fees') {
    my $fees=$id eq 'billing-event-fees';
    my $from=$fees?'cust_event_fee '.FS::cust_event_fee->join_sql:'cust_event '.FS::cust_event->join_sql;
    my @cols=(col('eventnum','Event #','integer','cust_event.eventnum'),@cust,col('date','Date','date','cust_event._date'),col('event','Event','text','part_event.event'),col('status','Status','text','cust_event.status'));
    push @cols,col('fee','Fee','text','part_fee.itemdesc'),col('invoice','Invoice #','integer','cust_bill_pkg.invnum') if $fees;
    return {from=>$from,where=>[$scope,($fees?'(fee_cust_bill.custnum IS NULL OR fee_cust_bill.custnum=cust_main.custnum)':())],fields=>[@base,date_field('date','Event date','cust_event._date'),field('eventpart','Event definition #','integer','cust_event.eventpart'),field('status','Status','select','cust_event.status',[['','All'],['done','Done'],['failed','Failed'],['new','New']])],cols=>\@cols,order=>'date,eventnum',note=>'Status summary; resend, fee deletion, reprocessing and event output are not available.'};
  }
  if ($id eq 'outgoing-messages') {
    return {from=>'cust_msg JOIN cust_main USING (custnum) LEFT JOIN msg_template USING (msgnum)',where=>[$scope],fields=>[@base,date_field('date','Message date','cust_msg._date'),field('status','Status','text','cust_msg.status'),field('msgtype','Message type','text','cust_msg.msgtype')],cols=>[col('id','Message #','integer','cust_msg.custmsgnum'),@cust,col('date','Date','date','cust_msg._date'),col('template','Template','text','msg_template.msgname'),col('type','Type','text','cust_msg.msgtype'),col('status','Status','text','cust_msg.status')],order=>'date,id',note=>'Customer-linked message metadata only; message bodies and unlinked/system messages are not included.'};
  }
  if ($id eq 'customer-contacts' || $id eq 'prospect-contacts') {
    my $prospect=$id eq 'prospect-contacts';
    my $owner=$prospect?'prospect_main':'cust_main';
    my $key=$prospect?'prospectnum':'custnum';
    my $other=$prospect?'cust_main':'prospect_main';
    my $otherkey=$prospect?'custnum':'prospectnum';
    my $other_scope=$u->agentnums_sql(table=>$other);
    my @owners=$prospect?(col('prospectnum','Prospect #','integer','prospect_main.prospectnum'),col('company','Company','text','prospect_main.company')):@cust;
    return {from=>"contact JOIN $owner ON contact.$key=$owner.$key LEFT JOIN contact_class ON contact_class.classnum=contact.classnum LEFT JOIN $other ON $other.$otherkey=contact.$otherkey",where=>[$u->agentnums_sql(table=>$owner),"(contact.$otherkey IS NULL OR $other_scope)"],fields=>[field('agentnum','Agent','agent',"$owner.agentnum"),field('classnum','Contact class #','integer','contact.classnum')],cols=>[col('contactnum','Contact #','integer','contact.contactnum'),@owners,col('first','First','text','contact.first'),col('last','Last','text','contact.last'),col('title','Title','text','contact.title'),col('type','Contact type','text','contact_class.classname'),col('email','Email','text',q{(SELECT string_agg(emailaddress, ', ' ORDER BY emailaddress) FROM contact_email WHERE contact_email.contactnum=contact.contactnum)}),col('phone','Phones','text',q{(SELECT string_agg(phonenum, ', ' ORDER BY phonetypenum) FROM contact_phone WHERE contact_phone.contactnum=contact.contactnum)})],order=>'last,first,contactnum'};
  }
  if ($id eq 'prospects' || $id eq 'prospects-advanced') {
    return {from=>'prospect_main LEFT JOIN part_referral USING (refnum)',where=>[$u->agentnums_sql(table=>'prospect_main')],fields=>[field('agentnum','Agent','agent','prospect_main.agentnum'),field('refnum','Advertising source #','integer','prospect_main.refnum'),field('include_disabled','Include disabled prospects','checkbox',undef,undef,0)],cols=>[col('prospectnum','Prospect #','integer','prospect_main.prospectnum'),col('company','Company','text','prospect_main.company'),col('date','Added','date','prospect_main.add_date'),col('referral','Advertising source','text','part_referral.referral'),col('disabled','Disabled','text','prospect_main.disabled')],order=>'prospectnum'};
  }
  if ($id eq 'quotations' || $id eq 'quotations-advanced') {
    my $pscope=$u->agentnums_sql(table=>'prospect_main');
    return {from=>'quotation LEFT JOIN cust_main ON cust_main.custnum=quotation.custnum LEFT JOIN prospect_main ON prospect_main.prospectnum=quotation.prospectnum',where=>["((quotation.custnum IS NOT NULL OR quotation.prospectnum IS NOT NULL) AND (quotation.custnum IS NULL OR $scope) AND (quotation.prospectnum IS NULL OR $pscope))"],fields=>[field('agentnum','Agent','agent','COALESCE(cust_main.agentnum,prospect_main.agentnum)'),date_field('date','Quotation date','quotation._date'),field('quotationnum','Quotation #','integer','quotation.quotationnum'),field('include_disabled','Include disabled quotations','checkbox',undef,undef,0)],cols=>[col('quotationnum','Quotation #','integer','quotation.quotationnum'),@cust,col('prospectnum','Prospect #','integer','quotation.prospectnum'),col('prospect','Prospect company','text','prospect_main.company'),col('date','Date','date','quotation._date'),col('description','Description','text','quotation.quotation_description'),col('close_date','Close date','date','quotation.close_date'),col('confidence','Confidence','integer','quotation.confidence')],order=>'date,quotationnum',note=>'Quotation metadata; setup/recurring quotation totals and their filters require a separate native implementation.'};
  }
  if ($id eq 'payment-application' || $id eq 'credit-application') {
    my $payment=$id eq 'payment-application';
    my ($line,$app,$transaction,$appkey,$linekey,$txnkey,$amount)=
      $payment ? qw(cust_bill_pay_pkg cust_bill_pay cust_pay billpaynum billpaypkgnum paynum paid)
               : qw(cust_credit_bill_pkg cust_credit_bill cust_credit creditbillnum creditbillpkgnum crednum amount);
    my $from="$line JOIN $app USING ($appkey) JOIN $transaction USING ($txnkey)"
      ." JOIN cust_bill_pkg USING (billpkgnum) JOIN cust_bill ON cust_bill.invnum=cust_bill_pkg.invnum"
      ." JOIN cust_main ON cust_main.custnum=cust_bill.custnum"
      ." LEFT JOIN cust_pkg ON cust_pkg.pkgnum=cust_bill_pkg.pkgnum AND cust_pkg.custnum=cust_main.custnum"
      ." LEFT JOIN part_pkg ON part_pkg.pkgpart=cust_pkg.pkgpart"
      ." LEFT JOIN pkg_class ON pkg_class.classnum=part_pkg.classnum";
    my $tax=q{CASE WHEN cust_bill_pkg.pkgnum=0 THEN 'tax' ELSE 'package' END};
    return {from=>$from,where=>[$scope,"$transaction.custnum=cust_main.custnum","$app.invnum=cust_bill.invnum",
      '(cust_bill_pkg.pkgnum=0 OR cust_pkg.pkgnum IS NOT NULL)'],
      fields=>[@base,date_field('invoice_date','Invoice date','cust_bill._date'),
        date_field('transaction_date',$payment?'Payment date':'Credit date',"$transaction._date"),
        date_field('application_date','Application date',"$app._date"),
        amount_field('amount',$payment?'Payment amount':'Credit amount',"$transaction.$amount"),
        amount_field('applied','Applied amount',"$line.amount"),
        field('usernum','Employee #','integer',"$transaction.usernum"),
        field('classnum','Package class #','integer','part_pkg.classnum'),
        field('line_type','Line type','select',$tax,[['','All'],['package','Package'],['tax','Tax']]),
        ($conf->exists('enable_taxclasses')?field('taxclass','Tax class','text','part_pkg.taxclass'):())],
      cols=>[col('record','Application line #','integer',"$line.$linekey"),@cust,
        col('transaction_num',$payment?'Payment #':'Credit #','integer',"$transaction.$txnkey"),
        col('transaction_date',$payment?'Payment date':'Credit date','date',"$transaction._date"),
        col('amount','Original amount','money',"$transaction.$amount"),
        col('applied','Applied amount','money',"$line.amount"),
        col('invnum','Invoice #','integer','cust_bill.invnum'),
        col('invoice_date','Invoice date','date','cust_bill._date'),
        col('application_date','Application date','date',"$app._date"),
        col('description','Item','text',q{COALESCE(NULLIF(cust_bill_pkg.itemdesc,''),part_pkg.pkg,'')}),
        col('pkgclass','Package class','text','pkg_class.classname'),
        ($conf->exists('enable_taxclasses')?col('taxclass','Tax class','text','part_pkg.taxclass'):()),
        col('line_type','Line type','text',$tax)],
      order=>'record',totals=>['applied'],
      note=>'One row per allocation. Only applied amounts are totaled; original transaction amounts may repeat. Legacy location, tax-exemption and overridden package filters are not yet ported.'};
  }
  if ($id eq 'package-discounts' || $id eq 'discount-detail') {
    my $detail=$id eq 'discount-detail';
    my $status=q{CASE WHEN COALESCE(cust_pkg_discount.disabled,'') <> 'Y' AND (COALESCE(discount.months,0)=0 OR COALESCE(cust_pkg_discount.months_used,0)<discount.months) THEN 'active' ELSE 'expired' END};
    my $from='cust_pkg_discount JOIN discount USING (discountnum) JOIN cust_pkg USING (pkgnum) JOIN part_pkg USING (pkgpart) JOIN cust_main ON cust_main.custnum=cust_pkg.custnum';
    $from.=' JOIN cust_bill_pkg_discount USING (pkgdiscountnum) JOIN cust_bill_pkg ON cust_bill_pkg.billpkgnum=cust_bill_pkg_discount.billpkgnum AND cust_bill_pkg.pkgnum=cust_pkg.pkgnum JOIN cust_bill ON cust_bill.invnum=cust_bill_pkg.invnum AND cust_bill.custnum=cust_main.custnum' if $detail;
    my @fields=(@base,field('discount_class','Discount class #','integer','discount.classnum'),field('usernum','Employee #','integer','cust_pkg_discount.usernum'),
      field('pkgpart','Package definition #','integer','part_pkg.pkgpart'));
    my @cols=(col('record',$detail?'Discount line #':'Package discount #','integer',$detail?'cust_bill_pkg_discount.billpkgdiscountnum':'cust_pkg_discount.pkgdiscountnum'),@cust,
      col('pkgnum','Package #','integer','cust_pkg.pkgnum'),col('package','Package','text','part_pkg.pkg'),
      col('discount','Discount','text','discount.name'));
    if ($detail) {
      push @fields,date_field('date','Invoice date','cust_bill._date'),amount_field('amount','Discount applied','cust_bill_pkg_discount.amount');
      push @cols,col('invnum','Invoice #','integer','cust_bill.invnum'),col('date','Invoice date','date','cust_bill._date'),
        col('amount','Discount applied','money','cust_bill_pkg_discount.amount'),col('months','Months','text','cust_bill_pkg_discount.months');
    } else {
      push @fields,field('status','Discount status','select',$status,[['','All'],['active','Active'],['expired','Expired']]);
      push @cols,col('status','Status','text',$status),col('amount','Fixed amount','money','discount.amount'),
        col('percent','Percent','text','discount.percent'),col('months','Duration (months)','text','discount.months'),
        col('used','Months used','text','cust_pkg_discount.months_used'),col('end_date','End date','date','cust_pkg_discount.end_date'),
        col('usernum','Employee #','integer','cust_pkg_discount.usernum');
    }
    return {from=>$from,where=>[$scope],fields=>\@fields,cols=>\@cols,order=>$detail?'date,record':'record',
      totals=>$detail?['amount']:[],note=>$detail?'Recorded applied discounts only; waived setup fees and historical override filters remain pending.':'Status follows the legacy native package-discount model; fixed amounts are not realized discount totals.'};
  }
  if ($id eq 'credit-limit') {
    return {from=>'cust_main_credit_limit JOIN cust_main USING (custnum)',where=>[$scope],
      fields=>[@base,date_field('date','Incident date','cust_main_credit_limit._date'),amount_field('amount','Attempted amount','cust_main_credit_limit.amount')],
      cols=>[col('record','Incident #','integer','cust_main_credit_limit.creditlimitnum'),@cust,col('date','Date','date','cust_main_credit_limit._date'),
        col('amount','Amount','money','cust_main_credit_limit.amount'),col('credit_limit','Credit limit','money','cust_main_credit_limit.credit_limit')],
      order=>'date,record',note=>'Restricted to the employee’s permitted agents, including when a customer number is supplied.'};
  }
  if ($id eq 'inventory-agent') {
    return {from=>'agent CROSS JOIN inventory_class LEFT JOIN inventory_item ON inventory_item.classnum=inventory_class.classnum AND inventory_item.agentnum=agent.agentnum',
      where=>[$u->agentnums_sql(table=>'agent'),q{COALESCE(agent.disabled,'') = ''}],
      fields=>[field('agentnum','Agent','agent','agent.agentnum'),field('classnum','Inventory class #','integer','inventory_class.classnum')],
      cols=>[col('agentnum','Agent #','integer','agent.agentnum'),col('agent','Agent','text','agent.agent'),
        col('classnum','Class #','integer','inventory_class.classnum'),col('class','Inventory class','text','inventory_class.classname'),
        col('available','Available','integer','COUNT(CASE WHEN inventory_item.itemnum IS NOT NULL AND COALESCE(inventory_item.svcnum,0)=0 THEN 1 END)'),
        col('used','In use','integer','COUNT(CASE WHEN inventory_item.svcnum>0 THEN 1 END)'),
        col('total','Total','integer','COUNT(inventory_item.itemnum)')],
      group=>' GROUP BY 1,2,3,4',order=>'agent,class,agentnum,classnum',totals=>[qw(available used total)],
      note=>'Agent-assigned inventory counts by class, including empty classes. Unassigned global inventory and inventory changes are excluded.'};
  }
  return;
}

sub service_info {
  my @out;
  for my $table (FS::part_svc->svc_tables) {
    next unless $table =~ /\Asvc_\w+\z/;
    my $info="FS::$table"->table_info;
    my $name=$info->{name_plural} || PL($info->{name});
    my $sorts=$info->{sorts} || ['svcnum'];
    $sorts=[$sorts] unless ref $sorts;
    my $fields=FS::part_svc->svc_table_fields($table);
    push @out,{table=>$table,name=>$name,singular=>$info->{name},sorts=>[map { [$_,$fields->{$_}{label_sort}||'by '.($fields->{$_}{label}||$_)] } @$sorts]};
  }
  return \@out;
}
sub entries {
  my ($u,$conf)=@_;
  my @saved=map { {id=>$_->searchnum,name=>$_->searchname} } grep { !$_->disabled } $u->saved_search;
  my @exports;
  my $services=[];
  if ($u->access_right('List services')) {
    $services=service_info();
    my $exports=FS::part_export::export_info();
    @exports=grep { /\A\w+\z/ && "FS::part_export::$_"->can('test_export_report') } sort keys %$exports;
  }
  my $entries=Freeside::Admin::ReportsCatalog::catalog($u,$conf,saved=>\@saved,services=>$services,exports=>\@exports);
  for my $entry (@$entries) {
    my $id=$entry->{id};
    my $spec=($id =~ /\A(?:customers-(?:number|last|company|referrals|usps)|zip-distribution|invoices(?:-open-(?:0|15|30|60|90|120)|-advanced|-void)?|invoice-lines|(?:payments|credits|refunds)(?:-pending|-void|-unapplied)?|packages(?:-advanced|-suspended|-unconfigured)?|package-contracts|unprovisioned-services|services-svc_\w+-\w+|billing-events|billing-event-fees|outgoing-messages|customer-contacts|prospect-contacts|prospects(?:-advanced)?|quotations(?:-advanced)?|sales-monthly|sales-daily|customer-signup|receivables|payment-application|credit-application|package-discounts|discount-detail|credit-limit|inventory-agent)\z/)?spec($id,$u,$conf):undef;
    # Existing advanced search doesn't yet implement legacy report filters.
    # Expose it as a related screen only with all its actual API rights.
    if ($id eq 'customers-advanced' && $u->access_right('View customer') &&
        ($u->access_right('List customers') || $u->access_right('List all customers'))) {
      $entry->{status}='related'; $entry->{route}='advanced-customers';
    } elsif ($id eq 'raw-sql' || $id eq 'saved-management') {
      $entry->{status}='blocked';
    } elsif ($spec) {
      $entry->{status}='native';
      $entry->{note}=$spec->{note} || '';
    } else {
      $entry->{status}='pending';
    }
  }
  return $entries;
}
sub find_entry {
  my ($u,$conf,$id)=@_;
  return unless defined($id) && $id =~ /\A[a-zA-Z0-9_-]{1,150}\z/;
  # Re-evaluate the allowlist against current native employee rights for every
  # detail or result request, not just when the report menu initially loads.
  my ($entry)=grep { $_->{id} eq $id } @{entries($u,$conf)};
  return $entry;
}
sub definition {
  my ($u,$conf,$id)=@_;
  my $entry=find_entry($u,$conf,$id) or return;
  return $entry unless $entry->{status} eq 'native';
  my $s=spec($id,$u,$conf);
  my @fields;
  for my $f (@{$s->{fields}}) {
    my %out=%$f; delete $out{expr};
    if ($f->{type} eq 'agent') {
      my $scope=$u->agentnums_sql(table=>'agent');
      my $agents=dbh()->selectall_arrayref("SELECT agentnum, agent FROM agent WHERE ($scope) ORDER BY agent, agentnum");
      $out{options}=[['','All permitted agents'],map { [@$_] } @$agents];
    }
    push @fields,\%out;
  }
  return {%$entry,fields=>\@fields,money_char=>($conf->config('money_char')||'$')};
}
sub invalid { die "REPORT_INPUT: $_[0]\n" }
sub iso_date {
  my ($date,$next)=@_;
  invalid('Use YYYY-MM-DD for dates') unless $date =~ /\A(\d{4})-(\d{2})-(\d{2})\z/;
  my ($year,$month,$day)=($1+0,$2+0,$3+0);
  invalid('Date is outside supported range') if $year<1970 || $year>2100;
  my $stamp=eval { timelocal(0,0,0,$day,$month-1,$year) };
  invalid('Invalid calendar date') if $@ || !defined $stamp;
  my @lt=localtime($stamp);
  invalid('Invalid calendar date') if $lt[3]!=$day || $lt[4]!=$month-1 || $lt[5]+1900!=$year;
  # End date is inclusive: advance to next *local* midnight, including DST.
  if ($next) {
    my @tomorrow=localtime($stamp+36*3600);
    $stamp=timelocal(0,0,0,@tomorrow[3,4],$tomorrow[5]+1900);
  }
  return $stamp;
}
sub get_value {
  my ($p,$key,$default)=@_;
  my $v=exists $p->{$key} ? $p->{$key} : $default;
  $v='' unless defined $v;
  invalid('Invalid filter value') if ref($v) || length($v)>200;
  return "$v";
}
sub filters {
  my ($s,$p)=@_;
  my @where=@{$s->{where}||[]};
  my @bind;
  my %values;
  for my $f (@{$s->{fields}}) {
    my ($key,$type,$expr)=@$f{qw(key type expr)};
    if ($type eq 'dates' || $type eq 'amount') {
      my ($start,$end)=map { get_value($p,$key.'_'.$_,'') } ('from','to');
      if ($type eq 'dates') {
        $start=iso_date($start,0) if length $start;
        $end=iso_date($end,1) if length $end;
      } else {
        for my $v ($start,$end) {
          invalid('Invalid monetary amount') if length($v) && $v !~ /\A-?\d{1,12}(?:\.\d{1,2})?\z/;
        }
      }
      invalid('Range start must not exceed range end') if length($start) && length($end) && ($type eq 'dates'?$start>=$end:$start>$end);
      if (length $start) { push @where,"($expr) >= ?"; push @bind,$start }
      if (length $end) { push @where,"($expr) ".($type eq 'dates'?'<':'<=')." ?"; push @bind,$end }
      next;
    }
    my $value=get_value($p,$key,$f->{default});
    $values{$key}=$value;
    if ($type eq 'checkbox') {
      invalid('Invalid checkbox value') unless $value =~ /\A(?:0|1|)\z/;
      push @where,"($expr) <> 0" if $value eq '1' && defined $expr;
      next;
    }
    next unless length($value);
    iso_date($value,0) if $type eq 'date';
    invalid('Invalid numeric filter') if ($type eq 'integer' || $type eq 'agent') && $value !~ /\A\d{1,10}\z/;
    invalid('Invalid selection') if $type eq 'select' && !grep { $value eq $_->[0] } @{$f->{options}};
    if (defined $expr) { push @where,"($expr) = ?"; push @bind,$value }
  }
  return (\@where,\@bind,\%values);
}
sub query {
  my ($s,$p,$u)=@_;
  my ($where,$bind,$v)=filters($s,$p);
  my %pkg_methods=('active'=>'active_sql','not yet billed'=>'not_yet_billed_sql','on hold'=>'on_hold_sql','suspended'=>'suspended_sql','cancelled'=>'cancelled_sql','one-time charge'=>'inactive_sql');
  if (($s->{kind}||'') eq 'aging') {
    require DateTime;
    my $as_of=$v->{as_of}?iso_date($v->{as_of},0):time;
    my $cutoff=DateTime->from_epoch(epoch=>$as_of,time_zone=>'local')->truncate(to=>'day')->add(days=>1)->subtract(seconds=>1);
    my $balance=sub {
      my ($start,$end)=@_;
      return FS::cust_main->balance_date_sql($cutoff->clone->subtract(days=>$start)->epoch,
        $end?$cutoff->clone->subtract(days=>$end)->epoch:'',cutoff=>$cutoff->epoch,unapplied_date=>1);
    };
    invalid('Age must be between 0 and 999 days') if length($v->{days}) && $v->{days}>999;
    push @$where,'('.$balance->($v->{days}||0,0).')'.($v->{negative} eq '1'?' <> 0':' > 0') unless $v->{all_customers} eq '1';
    my @buckets=([0,30,'0–30 days'],[30,60,'30–60 days'],[60,90,'60–90 days'],[90,0,'90+ days'],[0,0,'Total balance']);
    my @keys;
    for my $b (@buckets) {
      my $key='age_'.$b->[0].'_'.$b->[1];
      push @keys,$key;
      push @{$s->{cols}},col($key,$b->[2],'money',$balance->($b->[0],$b->[1]));
    }
    $s->{totals}=\@keys; $s->{order}='custnum';
  } elsif (($s->{kind}||'') eq 'zip') {
    my $column=$v->{column} eq 'ship'?'ship_locationnum':'bill_locationnum';
    my $zip=$v->{ignore_plus4} eq '1' ? q{CASE WHEN cust_location.zip LIKE '_____-____' THEN SUBSTRING(cust_location.zip FROM 1 FOR 5) ELSE COALESCE(cust_location.zip,'') END} : q{COALESCE(cust_location.zip,'')};
    $s->{from}="cust_main JOIN cust_location ON cust_main.$column=cust_location.locationnum AND cust_location.custnum=cust_main.custnum";
    push @$where,$u->agentnums_sql(table=>'cust_main');
    my %methods=map { $_=>$_.'_sql' } qw(prospect uncancel active susp cancel);
    if (my $method=$methods{$v->{status}}) { push @$where,FS::cust_main->$method() }
    if ($v->{svcdb}) {
      # validated against the static ZIP form allowlist above, never raw SQL
      my $table=$v->{svcdb};
      push @$where,"EXISTS (SELECT 1 FROM $table JOIN cust_svc USING (svcnum) JOIN cust_pkg USING (pkgnum) WHERE cust_pkg.custnum=cust_main.custnum)";
    }
    $s->{cols}=[col('zip','ZIP code','text',$zip),col('customers','Customers','integer','COUNT(*)')];
    $s->{group}=' GROUP BY 1';
    $s->{order}='customers DESC,zip';
    $s->{totals}=['customers'];
  } elsif (exists $v->{status} && $s->{from}=~/\Acust_pkg / && $pkg_methods{$v->{status}}) {
    my $method=$pkg_methods{$v->{status}};
    push @$where,FS::cust_pkg->$method();
  }
  if (exists $v->{promised} && $v->{promised}) {
    my @today=localtime();
    my $midnight=timelocal(0,0,0,@today[3,4],$today[5]+1900);
    push @$where,$v->{promised} eq 'none'?'cust_bill.promised_date IS NULL':$v->{promised} eq 'past'?"cust_bill.promised_date < $midnight":"cust_bill.promised_date >= $midnight";
  }
  if (exists $v->{include_disabled} && $v->{include_disabled} ne '1') {
    my $table=$s->{from}=~/\Aquotation /?'quotation':'prospect_main';
    push @$where,"COALESCE($table.disabled,'') <> 'Y'";
  }
  if (exists $v->{include_cancelled} && $v->{include_cancelled} ne '1') {
    push @$where,FS::cust_main->uncancel_sql;
  }
  my $select=join(', ',map { "$_->[3] AS $_->[0]" } @{$s->{cols}});
  my $sql="SELECT $select FROM $s->{from} WHERE (".join(') AND (',@$where).')'.($s->{group}||'');
  # Order expressions are always predefined or a validated result-column key.
  my %columns=map { $_->[0]=>1 } @{$s->{cols}};
  my $sort=get_value($p,'sort','');
  my $dir=get_value($p,'direction','asc');
  invalid('Invalid sort direction') unless $dir =~ /\A(?:asc|desc)\z/;
  invalid('Invalid sort column') if $sort && !$columns{$sort};
  my $order=$sort?"$sort ".uc($dir).' NULLS LAST, '.$s->{order}:$s->{order};
  my $total_expr=join('',map { ", COALESCE(SUM($_) OVER (),0) AS total_$_" } @{$s->{totals}||[]});
  my $page=get_value($p,'page',1);
  my $size=get_value($p,'size',50);
  invalid('Invalid page') unless $page =~ /\A[1-9]\d{0,4}\z/;
  invalid('Invalid page size') unless $size =~ /\A(?:25|50|100)\z/;
  my $export=get_value($p,'export',0);
  invalid('Invalid export option') unless $export =~ /\A[01]\z/;
  my $limit=$export?10001:$size+1;
  my $offset=$export?0:($page-1)*$size;
  return {sql=>"SELECT report_rows.*, COUNT(*) OVER () AS total_count$total_expr FROM ($sql) report_rows ORDER BY $order LIMIT ? OFFSET ?",bind=>[@$bind,$limit,$offset],page=>0+$page,size=>0+$size,export=>0+$export,columns=>[map { {key=>$_->[0],label=>$_->[1],type=>$_->[2]} } @{$s->{cols}}],totals=>$s->{totals}||[]};
}
sub run {
  my ($u,$conf,$id,$p)=@_;
  my $entry=find_entry($u,$conf,$id) or return;
  return unless $entry->{status} eq 'native';
  my $s=spec($id,$u,$conf);
  return graph_run($u,$conf,$id,$s,$p) if ($s->{kind}||'') eq 'graph';
  my $query=query($s,$p,$u);
  my $rows=dbh()->selectall_arrayref($query->{sql},{Slice=>{}},@{$query->{bind}});
  my $total=@$rows?0+$rows->[0]{total_count}:0;
  my %totals=map { $_=>@$rows?$rows->[0]{"total_$_"}:0 } @{$query->{totals}};
  my $limit=$query->{export}?10000:$query->{size};
  my $more=@$rows>$limit?1:0;
  pop @$rows if $more;
  for my $row (@$rows) {
    delete $row->{total_count};
    delete $row->{"total_$_"} for @{$query->{totals}};
  }
  return {columns=>$query->{columns},rows=>$rows,page=>$query->{page},size=>$query->{size},more=>$more,total=>$total,totals=>\%totals,
          money_char=>$conf->config('money_char')||'$',customer_links=>$u->access_right('View customer')?1:0};
}
# Use only audited native observables; each calls in_time_period_and_agent
# or combines observables that do.
sub graph_run {
  my ($u,$conf,$id,$s,$p)=@_;
  my (undef,undef,$v)=filters($s,$p);
  invalid('Choose both dates') unless $v->{from} && $v->{to};
  my $start=iso_date($v->{from},0);
  my $end=iso_date($v->{to},1);
  invalid('Start must be on or before end') unless $start<$end;
  my @start=localtime($start);
  my @end=localtime($end-1);
  my $daily=$id eq 'sales-daily';
  invalid('Daily reports are limited to 31 days') if $daily && $end-$start>31*86400+7200;
  my $months=($end[5]-$start[5])*12+$end[4]-$start[4]+1;
  invalid('Monthly reports are limited to 24 months') if !$daily && ($months<1 || $months>24);
  my @items=$id eq 'customer-signup' ? ('signups') :
    ($v->{exclude_discount} eq '1'?'invoiced':'gross',
     qw(discounted netsales credits netcredits payments receipts refunds netrefunds cashflow netcashflow));
  my %names=(signups=>'Signups',invoiced=>'Invoiced sales',gross=>'Gross sales',discounted=>'Discounts',
    netsales=>'Net sales',credits=>'Gross credits',netcredits=>'Applied credits',payments=>'Gross receipts',
    receipts=>'Applied receipts',refunds=>'Gross refunds',netrefunds=>'Applied refunds',cashflow=>'Gross cashflow',netcashflow=>'Net cashflow');
  require FS::Report::Table::Monthly;
  require FS::Report::Table::Daily if $daily;
  my $class=$daily?'FS::Report::Table::Daily':'FS::Report::Table::Monthly';
  my %options=(items=>\@items,start_month=>$start[4]+1,start_year=>$daily?$start[5]:$start[5]+1900,
    end_month=>$end[4]+1,end_year=>$daily?$end[5]:$end[5]+1900,
    start_day=>$start[3],end_day=>$end[3],agentnum=>$v->{agentnum}||'',
    cust_classnum=>$v->{customer_class}?[$v->{customer_class}]:[],
    refnum=>$v->{refnum}||'',params=>[map { [($v->{pkg_classnum}?('pkg_classnum'=>$v->{pkg_classnum}):()),
      ($daily && $v->{refnum}?('refnum'=>$v->{refnum}):())] } @items]);
  $options{'12mo'}=1 if !$daily && ($v->{rolling}||'') eq '1';
  my $data=$class->new(%options)->data;
  die 'Freeside report error' if $data->{error};
  my @cols=({key=>'period',label=>'Period',type=>'text'},map { {key=>$_,label=>$names{$_},type=>$_ eq 'signups'?'integer':'money'} } @items);
  my @rows;
  my %totals;
  for my $i (0..$#{$data->{label}}) {
    my %row=(period=>$data->{label}[$i]);
    for my $j (0..$#items) {
      my $value=$data->{data}[$j][$i]||0;
      $row{$items[$j]}=$value;
      $totals{$items[$j]}+=$value unless $options{'12mo'};
    }
    push @rows,\%row;
  }
  return {columns=>\@cols,rows=>\@rows,totals=>\%totals,total=>scalar @rows,page=>1,size=>scalar @rows,more=>0,graph=>1,
    money_char=>$conf->config('money_char')||'$',customer_links=>0};
}

1;
