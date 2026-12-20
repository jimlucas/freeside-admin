package Freeside::Admin::ReportsCatalog;
use strict;
use warnings;

# Mirrors the leaf entries and visibility rules of Freeside 3.93
# httemplate/elements/menu.html (FREESIDE_3_BRANCH bcc54ae).
# The catalog is also the allowlist for report execution. A catalog entry
# alone is NOT an implementation or permission to execute arbitrary URLs.
sub catalog {
  my ($u,$conf,%opt)=@_;
  my @items;
  my $right=sub { scalar grep { $u->access_right($_) } @_ };
  my $add=sub {
    my ($category,$id,$title,$path,$ok,$desc)=@_;
    return unless $ok;
    push @items,{category=>$category,id=>$id,title=>$title,source=>$path,description=>$desc||''};
  };
  my $group=sub {
    my ($cat,$ok,@rows)=@_;
    for my $r (@rows) {
      $add->($cat,@$r[0..2],$ok,$r->[3]);
    }
  };
  my $financial=$right->('Financial reports');
  my $customers=$right->('List customers','List contacts','Advanced customer search','List zip codes','Financial reports','Customers: Customer churn report');
  my $invoices=$right->('List invoices');
  my $packages=$right->('List packages');
  my $services=$right->('List services');
  my $usage=$right->('List rating data');
  my $config=$right->('Configuration');
  my $payments=$right->('Basic payment and refund reports');
  my $contacts=$right->('List contacts');
  my $tickets=$conf->config('ticket_system');
  my @saved=@{$opt{saved}||[]};
  for my $s (@saved) {
    $add->('Saved searches','saved-'.$s->{id},$s->{name},'saved_search',1,'Employee-owned saved search');
  }
  $add->('Saved searches','saved-management','My saved searches','browse/saved_search.html',scalar @saved,'Manage saved searches and subscriptions');
  $group->('Prospects',$right->('List prospects'),
    ['prospects','List prospects','search/prospect_main.html'],
    ['prospects-advanced','Advanced prospect reports','search/report_prospect_main.html']);
  $add->('Prospects','prospect-contacts','Prospect contacts','search/report_contact.html?link=prospect_main',$contacts);
  $group->('Quotations',$right->('List quotations'),
    ['quotations','List quotations','search/quotation.html'],
    ['quotations-advanced','Advanced quotation reports','search/report_quotation.html']);
  if ($customers) {
    $group->('Customers / List customers',$right->('List all customers'),
      ['customers-number','By customer number','search/cust_main.cgi?browse=custnum'],
      ['customers-last','By last name','search/cust_main.cgi?browse=last'],
      ['customers-company','By company name','search/cust_main.cgi?browse=company'],
      ['customers-referrals','With referrals','search/cust_main.html?with_referrals=1']);
    $add->('Customers / List customers','customers-tickets','By active trouble tickets','search/cust_main.cgi?browse=tickets',$right->('List all customers') && $tickets);
    $add->('Customers / List customers','customers-usps','With USPS-unvalidated addresses','search/cust_main.cgi?browse=uspsunvalid',$right->('List all customers') && $conf->config('usps_webtools-userid') && $conf->config('usps_webtools-password'));
    $add->('Customers','zip-distribution','ZIP code distribution','search/report_cust_main-zip.html',$right->('List zip codes'),'Customers grouped by ZIP code');
    $add->('Customers','customer-signup','Customer signup report','graph/report_cust_signup.html',$financial);
    $add->('Customers','customer-churn','Customer churn report','graph/report_cust_churn.html',$right->('Customers: Customer churn report'));
    $add->('Customers','signup-date','Signup date report','graph/report_signupdate.html',$financial);
    $add->('Customers','customers-advanced','Advanced customer reports','search/report_cust_main.html',$right->('Advanced customer search'));
    $group->('Customers',$contacts,
      ['customer-contacts','Customer contacts','search/report_contact.html?link=cust_main'],
      ['customer-timespan','Customer timespan','search/report_cust_timespan.html']);
  }
  for my $days (0,15,30,60,90,120) {
    my $label=$days ? "$days day open invoices" : 'All open invoices';
    my $suffix=$days||'';
    $add->('Invoices / Open invoices',"invoices-open-$days",$label,"search/cust_bill.html?OPEN${suffix}_date",$invoices);
  }
  $group->('Invoices',$invoices,
    ['invoices','All invoices','search/cust_bill.html?date'],
    ['invoices-advanced','Advanced invoice reports','search/report_cust_bill.html'],
    ['invoice-lines','Line items','search/report_cust_bill_pkg.html'],
    ['invoices-void','Voided invoices','search/report_cust_bill_void.html']);
  $group->('Discounts',$financial,
    ['discount-graph','Discount graph','graph/report_cust_bill_pkg_discount.html'],
    ['discount-detail','Discount detail','search/report_cust_bill_pkg_discount.html'],
    ['package-discounts','Package discounts','search/report_cust_pkg_discount.html']);
  $add->('Payments','payments','Payments','search/report_cust_pay.html',$payments);
  $add->('Payments','payment-application','Payment application detail','search/report_cust_bill_pay_pkg.html',$financial);
  $add->('Payments','payments-pending','Pending payments','search/cust_pay_pending.html?magic=_date;statusNOT=done',$right->('View customer pending payments') && $payments);
  $group->('Payments',$financial && $payments,
    ['payments-unapplied','Unapplied payments','search/report_cust_pay.html?unapplied=1'],
    ['payments-void','Voided payments','search/report_cust_pay.html?void=1']);
  $add->('Payments','payment-batches','Payment batches','search/pay_batch.html',$financial && ($conf->exists('batch-enable')||$conf->config('batch-enable_payby')));
  $add->('Payments','payment-aging','Unapplied payment aging','search/report_unapplied_cust_pay.html',$financial);
  $add->('Payments','payment-history','Deleted payments / Payment history table','search/report_h_cust_pay.html',$financial && $conf->exists('payment-history-report'));
  if ($packages) {
    $add->('Packages','package-definitions','Package definitions (by # active)','browse/part_pkg.cgi?active=1',$right->('Edit package definitions','Edit global package definitions'));
    $group->('Packages',$financial,
      ['package-costs','Package costs','graph/report_cust_pkg_cost.html'],
      ['package-churn','Package churn','graph/report_cust_pkg.html']);
    $group->('Packages',1,
      ['packages','All customer packages','search/cust_pkg.cgi?pkgnum'],
      ['packages-suspended','Suspended customer packages','search/cust_pkg.cgi?magic=suspended'],
      ['packages-unconfigured','Customer packages with unconfigured services','search/cust_pkg.cgi?APKG_pkgnum'],
      ['package-contracts','Contract end dates','search/report_cust_pkg-date.html?date=contract_end'],
      ['packages-advanced','Advanced package reports','search/report_cust_pkg.html']);
    $group->('Packages',$right->('Summarize packages'),
      ['package-summary','Package summary','search/cust_pkg_summary.html'],
      ['suspension-summary','Suspension summary','search/cust_pkg_susp.html']);
    $add->('Packages','fcc-477','FCC Form 477','search/report_477.html',$conf->exists('part_pkg-show_fcc_options'));
  }
  if ($services) {
    $add->('Services','service-definitions','Service definitions','browse/part_svc.cgi?orderby=active',$config);
    $add->('Services','unprovisioned-services','Unprovisioned services','search/report_unprovisioned_services.html',1);
    for my $svc (@{$opt{services}||[]}) {
      my ($table,$name,$singular,$sorts)=@$svc{qw(table name singular sorts)};
      next unless $right->("Services: $name");
      my $cat="Services / $name";
      for my $s (@$sorts) {
        my ($sort,$label)=@$s;
        my $title='All '.lc($name);
        $title.=" $label" if @$sorts>1;
        $add->($cat,"services-$table-$sort",$title,"search/$table.cgi?magic=all;sortby=$sort",1);
      }
      $add->($cat,'services-never-login',"All ".lc($name).' never logged in',"search/$table.cgi?magic=nologin;sortby=svcnum",$table eq 'svc_acct');
      if ($table eq 'svc_phone') {
        $group->($cat,1,
          ['phone-usage',"$name total usage by time period",'search/report_svc_phone_usage.html'],
          ['phone-state',"$name by state",'search/phone_state.html'],
          ['phone-availability','Phone number (DID) availability','search/report_phone_avail.html'],
          ['phone-inventory','Inventory/Provisioning Status','search/phone_inventory_provisioned.html']);
      }
      $add->($cat,"services-$table-unlinked",'Unlinked '.lc($name),"search/$table.cgi?magic=unlinked;sortby=".$sorts->[0][0],$right->('View/link unlinked services'));
      $add->($cat,"services-$table-advanced","Advanced ".lc($singular)." reports","search/report_$table.html",$table =~ /^svc_(acct|broadband|hardware|phone|fiber)$/ && $right->("Services: $name: Advanced search"));
      $add->($cat,'dsl-qualification','Qualifications','search/qual.cgi',$table eq 'svc_dsl');
    }
    for my $export (@{$opt{exports}||[]}) {
      $add->('Services / Exports',"export-$export","$export export test","search/report_svc_export_test.cgi?export=$export",1);
    }
  }
  $group->('Inventory',$config,
    ['inventory-agent','Inventory by agent','search/report_agent_inventory.html'],
    ['inventory-activity','Inventory activity','search/report_h_inventory_item.html']);
  if ($usage) {
    $group->('Usage',$right->('Usage: RADIUS sessions'),
      ['radius-sessions','RADIUS sessions','search/sqlradius.html'],
      ['radius-usage','RADIUS data usage','search/report_sqlradius_usage.html']);
    $add->('Usage','cdrs','Call Detail Records (CDRs)','search/report_cdr.html',$right->('Usage: Call Detail Records (CDRs)'));
    $add->('Usage','cdrs-unrateable','Unrateable CDRs','search/cdr.html?freesidestatus=failed;cdrbatchnum=_ALL_',$right->('Usage: Unrateable CDRs'));
    $add->('Usage','cdrs-profit','Customer CDRs Profit/Loss','search/report_customer_cdr_profit.html',$financial);
    $group->('Usage',$right->('Usage: Time worked'),
      ['time-worked','Time worked','search/report_rt_transaction.html'],
      ['time-ticket','Time worked summary per ticket','search/report_rt_ticket.html'],
      ['time-customer','Time worked summary per customer','search/report_rt_cust.html']);
  }
  $group->('Tickets / Statistics',$tickets,
    ['rt-queue-day','Tickets per day per Queue','rt/RTx/Statistics/CallsQueueDay'],
    ['rt-queue-status','Ticket status by Queue','rt/RTx/Statistics/OpenStalled'],
    ['rt-multiple-queues','Tickets per day (multiple Queues)','rt/RTx/Statistics/CallsMultiQueue'],
    ['rt-day-of-week','Tickets per Day of Week','rt/RTx/Statistics/DayOfWeek'],
    ['rt-resolution','Time to resolve','rt/RTx/Statistics/Resolution'],
    ['rt-resolution-scatter','Time to resolve (scatter graph)','rt/RTx/Statistics/TimeToResolve']);
  $add->('Tickets','rt-advanced','Advanced ticket reports','rt/Search/Build.html?NewQuery=1',$tickets);
  $add->('Employees','employee-commission','Employee Commission Report','search/report_employee_commission.html',$right->('Employees: Commission Report'));
  $add->('Employees','employee-audit','Employee Audit Report','search/report_employee_audit.html',$right->('Employees: Audit Report'));
  $group->('Billing events',$right->('Billing event reports'),
    ['billing-events','Billing events','search/report_cust_event.html'],
    ['billing-event-fees','Billing event fees','search/report_cust_event_fee.html']);
  $group->('Financial / Sales',$financial,
    ['sales-monthly','Sales, Credits and Receipts','graph/report_money_time.html'],
    ['sales-daily','Daily Sales, Credits and Receipts','graph/report_money_time_daily.html'],
    ['sales','Sales Report','graph/report_cust_bill_pkg.html'],
    ['rated-call-sales','Rated Call Sales Report','graph/report_cust_bill_pkg_detail.html'],
    ['sales-advertising','Sales with Advertising Source','search/report_cust_bill_pkg_referral.html']);
  $group->('Financial / Credits',$financial,
    ['credits','Credit Report','search/report_cust_credit.html'],
    ['credit-application','Credit application detail','search/report_cust_credit_bill_pkg.html'],
    ['credits-unapplied','Unapplied Credits','search/report_cust_credit.html?unapplied=1'],
    ['credits-void','Voided Credits','search/report_cust_credit_void.html']);
  $group->('Financial / Refunds',$financial && $payments,
    ['refunds','Refund Report','search/report_cust_refund.html'],
    ['refunds-unapplied','Unapplied Refunds','search/report_cust_refund.html?unapplied=1']);
  $group->('Financial / Commissions',$financial,
    ['agent-commission','Agent Commissions','search/report_agent_commission.html'],
    ['agent-commission-package','Agent Commissions Per Package','search/report_agent_commission_pkg.html'],
    ['sales-commission','Sales Person Commissions','search/report_sales_commission.html'],
    ['sales-commission-package','Sales Person Commissions Per Package','search/report_sales_commission_pkg.html'],
    ['agent-credits-payments','Agent Credits and Payments','search/report_agent_credit_payment.html']);
  $add->('Financial / Commissions','employee-commission-financial','Employee Commissions','search/report_employee_commission.html',$financial && $right->('Employees: Commission Report'));
  $add->('Financial','receivables','A/R Aging','search/report_receivables.html',$financial || $right->('Receivables report'));
  $group->('Financial',$financial,
    ['prepaid-income','Prepaid Income','search/report_prepaid_income.html'],
    ['tax-liability','Tax Liability'.($conf->exists('enable_taxproducts')?' (internal tax data)':''),'search/report_tax.html'],
    ['monthly-sales-taxes','Monthly Sales and Taxes','search/tax_sales.html'],
    ['e911','E911 Fee Summary','search/report_e911.html'],
    ['customer-accounting','Customer Accounting Summary','search/report_customer_accounting_summary.html']);
  $add->('Financial','tax-vendor','Tax Liability (vendor tax data)','search/report_newtax.html',$financial && $conf->exists('enable_taxproducts'));
  $add->('Logs','credit-limit','Credit limit incidents','search/report_cust_main_credit_limit.html',$usage);
  $add->('Logs','system-log','System log','search/log.html',$right->('View system logs','Configuration'));
  $add->('Logs','outgoing-messages','Outgoing messages','search/cust_msg.html',$right->('View email logs'));
  $add->('SQL Query','raw-sql','SQL Query','search/report_sql.html',$right->('Raw SQL'));
  return \@items;
}
# Convert the authorized, status-enriched catalog into the shared navigation
# contract. Preserve catalog order and merge repeated category paths.
sub navigation {
  my ($entries)=@_;
  my $root={label=>'Reports',children=>[]};
  for my $entry (@$entries) {
    my $parent=$root;
    my @path=split /\s+\/\s+/, $entry->{category};
    # A category identical to its only leaf is not a useful extra level.
    pop @path if @path && $path[-1] eq $entry->{title} && $entry->{id} eq 'raw-sql';
    for my $label (@path) {
      my ($group)=grep { exists $_->{children} && $_->{label} eq $label } @{$parent->{children}};
      unless ($group) {
        $group={label=>$label,children=>[]};
        push @{$parent->{children}},$group;
      }
      $parent=$group;
    }
    my $url=$entry->{status} eq 'related' ? '#'.$entry->{route} : '#reports/'.$entry->{id};
    push @{$parent->{children}},{label=>$entry->{title},url=>$url,status=>$entry->{status},
      tooltip=>join(' — ',grep { length } ($entry->{status}||'', $entry->{description}||''))};
  }
  return @{$root->{children}} ? $root : undef;
}
1;
