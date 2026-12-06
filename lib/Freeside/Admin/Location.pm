package Freeside::Admin::Location;
use strict;
use warnings;
use FS::cust_location;
sub serialize {
  my ($l)=@_;
  return undef unless $l;
  return { (map { $_=>scalar($l->get($_)//'') } qw(locationnum locationname address1 address2 city state zip country)), disabled=>$l->disabled?1:0 };
}
sub locations {
  my ($r,$show)=@_;
  my ($bill,$ship)=($r->bill_location,$r->ship_location);
  my %primary=map { $_->locationnum=>1 } grep {$_} ($bill,$ship);
  my (@active,@disabled);
  for my $l ($r->cust_location) {
    next if $primary{$l->locationnum};
    if ($l->disabled) { push @disabled,serialize($l) if $show; }
    else { push @active,serialize($l); }
  }
  return {billing=>serialize($bill),service=>serialize($ship),active=>\@active,disabled=>\@disabled};
}
1;
