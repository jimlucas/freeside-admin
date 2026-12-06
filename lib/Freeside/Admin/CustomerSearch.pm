package Freeside::Admin::CustomerSearch;
use strict;
use warnings;
use FS::UID qw(dbh);
use FS::cust_main::Search ();
sub customers {
  my ($u,$q,$page)=@_;
  $q=substr($q,0,200);
  $q =~ s/^\s+|\s+$//g;
  $page=1 unless $page =~ /\A[1-9][0-9]{0,4}\z/;
  my $db=dbh();
  my $scope=$u->agentnums_sql(table=>'cust_main');
  my $ids;
  my $offset=($page-1)*50;
  if (length $q) {
    # Legacy smart_search interpolates email and some numeric inputs.
    # Restrict native input; do not invoke its payment-card search branch.
    my $card=$q; $card =~ s/[\s-]//g; $card =~ s/[*. _]/x/g;
    my @matches;
    if ($q !~ /['\\\x00-\x1f]/ && $card !~ /\A[0-9x]{15,16}\z/i) {
      @matches=FS::cust_main::Search::smart_search(search=>$q);
    }
    my %seen;
    my @ids=grep { /\A[0-9]+\z/ && !$seen{$_}++ } map { $_->custnum } @matches;
    # Parameterized fallback also handles apostrophes and partial names.
    my $like='%'.$q.'%';
    my $filter="(CAST(custnum AS text) LIKE ? OR COALESCE(company,'') ILIKE ? OR CONCAT_WS(' ',first,last) ILIKE ? OR CONCAT_WS(' ',last,first) ILIKE ?)";
    my @bind=($like)x4;
    if (@ids) { $filter.=" OR custnum IN (".join(',',map {'?'} @ids).")"; push @bind,@ids; }
    $ids=$db->selectcol_arrayref("SELECT custnum FROM cust_main WHERE ($scope) AND ($filter) ORDER BY LOWER(last),LOWER(first),custnum LIMIT 51 OFFSET ?",undef,@bind,$offset);
  } else {
    $ids=$db->selectcol_arrayref("SELECT custnum FROM cust_main WHERE ($scope) ORDER BY custnum DESC LIMIT 51 OFFSET ?",undef,$offset);
  }
  my $more=@$ids>50; pop @$ids if $more;
  return {page=>0+$page,more=>$more?1:0,rows=>[map { Freeside::Admin::Core::summary(Freeside::Admin::Core::record($_)) } @$ids]};
}
1;
