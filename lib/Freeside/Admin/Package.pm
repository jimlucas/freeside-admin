package Freeside::Admin::Package;
use strict;
use warnings;

# Match FS::cust_pkg->part_svc: native part_pkg->pkg_svc supplies the
# effective nonzero allowances (including linked service add-ons).
# Count the native cust_svc list once, retaining services no longer defined.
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
    services=>\@services,service_definitions=>\@definitions,
  };
}
1;
