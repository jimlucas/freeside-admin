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
