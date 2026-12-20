package Freeside::Admin::Package;
use strict;
use warnings;
use Time::Local qw(timelocal);

# Match FS::cust_pkg->part_svc: native part_pkg->pkg_svc supplies the
# effective nonzero allowances (including linked service add-ons).
# Count the native cust_svc list once, retaining services no longer defined.
# Six calendar months ago, clamped to the last day of the target month.
# Include the entire cutoff day in the server's local timezone.
sub cancellation_cutoff {
  my ($now)=@_;
  my (undef,undef,undef,$day,$month,$year)=localtime($now);
  $year+=1900;
  $month-=6;
  if ($month<0) { $month+=12; $year--; }
  my $leap=($year%4==0 && ($year%100!=0 || $year%400==0));
  my @days=(31,$leap?29:28,31,30,31,30,31,31,30,31,30,31);
  $day=$days[$month] if $day>$days[$month];
  return timelocal(0,0,0,$day,$month,$year);
}

sub one_time {
  my ($p)=@_;
  my $freq=$p->freq;
  $freq=$p->part_pkg->freq unless defined($freq) && length($freq);
  return !defined($freq) || $freq eq '' || $freq eq '0';
}

# Match the requested visual grouping, retaining all non-cancelled packages.
sub display_packages {
  my ($show_old,$now,@packages)=@_;
  my $cutoff=cancellation_cutoff($now);
  my @rows;
  my $older=0;
  for my $p (@packages) {
    my $cancel=0+($p->get('cancel')||0);
    my $old=$cancel && $cancel<$cutoff;
    $older++ if $old;
    next if $old && !$show_old;
    my $rank=one_time($p) ? 3 : $cancel ? 2 : $p->status eq 'active' ? 0 : 1;
    push @rows,[$rank,0+$p->pkgnum,$p];
  }
  my @visible=map { $_->[2] } sort { $a->[0]<=>$b->[0] || $a->[1]<=>$b->[1] } @rows;
  return (\@visible,$older);
}

# Respect the same display preferences used by the legacy package view:
# packages/section.html and view/cust_main/packages.html, FREESIDE_3_BRANCH.
sub display_preferences {
  my ($employee,$conf)=@_;
  return {
    show_pkgnum=>$employee->option('show_pkgnum')?1:0,
    group_by_location=>$conf->exists('cust_pkg-group_by_location')?1:0,
  };
}

# Include only locations that have a service role: the customer's default
# service location and locations explicitly assigned to visible packages.
# Billing-only addresses (current or historic) cannot enter this set.
sub service_location_ids {
  my ($ship,@packages)=@_;
  return {map { $_=>1 } grep {$_} ($ship,map { $_->locationnum } @packages)};
}

# The location map contains only the scoped customer's own service locations.
# A missing assignment may use the default service address, never the billing
# address; a dangling or foreign reference must not reveal another address.
sub display_location {
  my ($locationnum,$locations,$ship)=@_;
  my $id=0+($locationnum||0);
  if ($id) {
    return { locationnum=>$id,location=>$locations->{$id},
             location_source=>$locations->{$id}?'assigned':'unavailable' };
  }
  if ($ship && $locations->{$ship}) {
    return { locationnum=>0,location=>$locations->{$ship},location_source=>'default_service' };
  }
  return { locationnum=>0,location=>undef,location_source=>'unassigned' };
}

# Mirror the legacy locations.html display guard: a non-cancelled package
# (including suspended/unbilled) or primary billing/service address protects
# the location from disabling. Never call disable_if_unused: it writes.
sub protected_locations {
  my ($bill,$ship,@packages)=@_;
  my %protected=map { $_=>1 } grep {$_} ($bill,$ship);
  for my $p (@packages) {
    my $id=$p->locationnum;
    $protected{$id}=1 if $id && !$p->get('cancel');
  }
  return \%protected;
}

sub location_header {
  my ($loc,$customer,$can_change,$protected)=@_;
  my $id=$loc->locationnum;
  # Native label_prefix honors cust_location-label_prefix. Always include a
  # defined manual locationname as specifically requested, even if the legacy
  # prefix is off or a different generated site ID is configured.
  my $prefix=$loc->label_prefix(cust_main=>$customer)//'';
  my $manual=$loc->locationname//'';
  my $address=$loc->location_label(no_prefix=>1,join_string=>', ',cust_main=>$customer)//'';
  for ($prefix,$manual,$address) { s/\s+/ /g; s/^ | $//g; }
  my $site=join(' · ',grep {length} ($prefix,$manual ne $prefix?$manual:''));
  my $label=length($site) ? $site.(length($address)?': '.$address:'') : $address;
  my $editable=$can_change && $id && !$loc->disabled;
  return {
    header_label=>$label,
    can_edit_location=>$editable?1:0,
    can_disable_location=>$editable && !$protected->{$id}?1:0,
  };
}

# Native packages/section.html combines the global and employee setting.
sub display_times {
  my ($employee,$conf)=@_;
  return ($conf->exists('cust_pkg-display_times') || $employee->option('cust_pkg-display_times'))?1:0;
}

# Legacy status.html and package.html action rules. These are visibility
# flags only, never permission to execute a write from this application.
sub package_controls {
  my ($p,$employee,$future_target)=@_;
  my $definition=$p->part_pkg;
  my $freq=$definition->freq//'';
  my $cancel=$p->get('cancel');
  my $susp=$p->get('susp');
  my $setup=$p->get('setup');
  my $supplemental=$p->main_pkgnum;
  my $pending=$p->change_to_pkgnum;
  my (@lifecycle,@management);
  if (!$cancel && !$supplemental) {
    if ($susp) {
      push @lifecycle,'Cancel now' if !$future_target && !$pending
        && $employee->access_right('Cancel customer package immediately');
    } elsif ($freq) {
      push @lifecycle,'Suspend now' if $employee->access_right('Suspend customer package');
      push @lifecycle,'Suspend later' if $employee->access_right('Suspend customer package later');
      push @lifecycle,($p->get('dundate')?'Edit suspension delay':'Delay suspend')
        if $employee->access_right('Delay suspension events');
      if (!$future_target && !$pending) {
        push @lifecycle,'Cancel now' if $employee->access_right('Cancel customer package immediately');
        push @lifecycle,'Cancel later' if $employee->access_right('Cancel customer package later');
      }
    } elsif (!$setup && !$future_target) {
      push @lifecycle,'Cancel now' if $employee->access_right('Cancel customer package immediately');
    }
  }
  if ($freq eq '0') {
    push @management,'Modify one-time charge' if $employee->access_right('Modify one-time charge');
  } elsif (!$cancel && !$future_target) {
    if ($supplemental) {
      push @management,'Edit dates' if $employee->access_right('Edit customer package dates');
    } else {
      push @management,'Change package' if $employee->access_right('Change customer package');
      push @management,'Edit dates' if $employee->access_right('Edit customer package dates')
        || $employee->access_right('Change package contract end date');
      push @management,'Customize' if $employee->access_right('Customize customer package');
    }
  }
  return {lifecycle_actions=>\@lifecycle,management_actions=>\@management};
}

# Legacy package.html / status.html: package-specific management form data.
# All flags are display permissions only; the new interface remains read-only.
sub package_edit_data {
  my ($p,$employee,$conf,$future_target)=@_;
  my $definition=$p->part_pkg;
  my $one_time=($definition->freq//'') eq '0';
  my $cancel=$p->get('cancel');
  my $supplemental=$p->main_pkgnum;
  my $change=$employee->access_right('Change customer package');
  my @discounts=$p->cust_pkg_discount_active;
  my @invoice_details;
  my @comments;
  for my $detail ($p->cust_pkg_detail) {
    push @invoice_details,$detail->detail if $detail->detailtype eq 'I';
    push @comments,$detail->detail if $detail->detailtype eq 'C';
  }
  my $add_discount=0;
  if ($employee->access_right('Discount customer package') && !@discounts) {
    if ($one_time) {
      $add_discount=!scalar($definition->part_pkg_discount);
    } elsif (!$cancel && !$supplemental && !$future_target && $definition->can_discount) {
      # section.html supplies part_pkg-term_discounts; package.html refers
      # to term_discounts. Honor the actual global setting here.
      $add_discount=!$conf->exists('part_pkg-term_discounts') || !scalar($definition->part_pkg_discount);
    }
  }
  return {
    definition_comment=>$definition->comment//'',
    discounts=>[map {
      my $discount=$_->discount;
      my $remaining=$discount->months ? $discount->months-($_->months_used||0) : undef;
      +{description=>$discount->description,
        remaining_months=>defined($remaining)?0+sprintf('%.2f',$remaining):undef}
    } @discounts],
    invoice_details=>\@invoice_details,
    comments=>\@comments,
    salesperson=>$p->salesnum ? ($p->salesperson//'') : '',
    salesnum=>0+($p->salesnum||0),
    setup_only=>$one_time?1:0,
    can_add_discount=>$add_discount?1:0,
    can_remove_discount=>@discounts && $employee->access_right('Discount customer package')?1:0,
    can_change_quantity=>$change && !$cancel && !$supplemental && !$one_time && $conf->exists('invoice-unitprice')?1:0,
    can_change_salesperson=>$change && !$cancel && !$supplemental?1:0,
    can_edit_invoice_details=>!$cancel && $employee->access_right('Edit customer package invoice details')?1:0,
    can_edit_comments=>$employee->access_right('Edit customer package comments')?1:0,
  };
}

sub package_dates {
  my ($p)=@_;
  my $def=$p->part_pkg;
  my $cancel=$p->get('cancel');
  my $susp=$p->get('susp');
  my $setup=$p->get('setup');
  my $show_next=!$cancel && (!$susp || $p->option('suspend_bill',1)
    || ($def->option('suspend_bill',1) && !$p->option('no_suspend_bill',1)));
  return {
    order=>0+($p->main_pkgnum?0:($p->get('order_date')||0)),
    setup=>0+($setup||0),
    last_bill=>0+($cancel && !$setup?0:($p->get('last_bill')||0)),
    next_bill=>0+($show_next?($p->get('bill')||0):0),
    prepaid=>$def->is_prepaid?1:0,
  };
}

# Follow the same change_pkgnum predecessor relation as old_cust_pkg, but
# restrict it to the already scoped customer's complete package list.
sub package_history {
  my ($p,$by_id,$actor)=@_;
  my %seen=($p->pkgnum=>1);
  my @history;
  my $current=$p;
  my $previous=$current->change_pkgnum;
  while ($previous && !$seen{$previous}++ && $by_id->{$previous}) {
    my $old=$by_id->{$previous};
    my $changed=0+($current->get('change_date')||0);
    my $who=$actor && $changed ? $actor->($current,$old,$changed) : undef;
    push @history,{
      id=>0+$old->pkgnum,name=>$old->part_pkg->pkg_comment(nopartpkg=>1),
      change_date=>$changed,changed_by=>defined($who)?"$who":'',
    };
    $current=$old;
    $previous=$current->change_pkgnum;
  }
  return {change_date=>0+($p->get('change_date')||0),history=>\@history};
}

# A package change creates a successor (insert) or replaces a scheduled
# target. Use the matching after-state audit snapshot, and for replace_new
# require its preceding replace_old snapshot to show a different transition.
# This avoids attributing a later unrelated edit to the employee who changed
# the package. Missing/partial audit records return no actor.
sub change_actor {
  my ($db,$custnum,$successor,$predecessor,$changed)=@_;
  return unless $changed;
  my ($user)=$db->selectrow_array(q{
    WITH snapshots AS (
      SELECT history_user,history_action,history_date,historynum,
             change_pkgnum,change_date,
             lag(history_action) OVER w AS prior_action,
             lag(change_pkgnum) OVER w AS prior_pkgnum,
             lag(change_date) OVER w AS prior_date
      FROM h_cust_pkg
      WHERE custnum=? AND pkgnum=?
      WINDOW w AS (ORDER BY historynum)
    )
    SELECT history_user FROM snapshots
    WHERE change_pkgnum=? AND change_date=? AND history_date>=change_date
      AND (history_action='insert' OR
           (history_action='replace_new' AND prior_action='replace_old'
            AND (prior_pkgnum IS DISTINCT FROM change_pkgnum
                 OR prior_date IS DISTINCT FROM change_date)))
    ORDER BY history_date,historynum LIMIT 1
  },undef,$custnum,$successor,$predecessor,$changed);
  return $user;
}

sub serialize {
  my ($p)=@_;
  my $definition=$p->part_pkg;
  my $quantity=0+($p->quantity || 1);
  my (%groups,@services);
  for my $ps ($definition->pkg_svc) {
    next unless $ps->quantity > 0;
    my $part=$ps->part_svc;
    my $key=0+$ps->svcpart;
    $groups{$key}={
      svcpart=>$key,name=>$part->svc,svcdb=>$part->svcdb,
      configured=>1,allowed=>$quantity*$ps->quantity,provisioned=>0,
    };
  }
  for my $svc ($p->cust_svc) {
    my $key=0+$svc->svcpart;
    my $part=$svc->part_svc;
    my $group=$groups{$key} ||= {
      svcpart=>$key,name=>$part->svc,svcdb=>$part->svcdb,
      configured=>0,allowed=>0,provisioned=>0,
    };
    $group->{provisioned}++;
    # The legacy view uses label's second value (username, DID, domain, etc.).
    # A missing/custom service record must not prevent displaying its ID.
    my (undef,$label)=eval { $svc->label };
    push @services,{
      id=>0+$svc->svcnum,name=>$part->svc,svcpart=>$key,
      label=>defined($label) ? "$label" : '',
    };
  }
  for my $group (values %groups) {
    my $remaining=$group->{allowed}-$group->{provisioned};
    $group->{remaining}=$remaining>0 ? $remaining : 0;
  }
  my @definitions=sort {
    $b->{configured}<=>$a->{configured} || $a->{svcpart}<=>$b->{svcpart}
  } values %groups;
  return {
    id=>0+$p->pkgnum,name=>$definition->pkg,status=>$p->status,
    quantity=>$quantity,cancelled=>$p->get('cancel')?1:0,
    cancel_date=>0+($p->get('cancel')||0),
    services=>\@services,service_definitions=>\@definitions,
  };
}
1;
