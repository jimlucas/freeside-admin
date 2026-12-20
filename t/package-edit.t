use strict;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/../lib";
use Freeside::Admin::Package;
{ package EditRecord;
  our $AUTOLOAD;
  sub new { my ($class,%fields)=@_; bless \%fields,$class }
  sub AUTOLOAD { my ($self)=@_; (my $field=$AUTOLOAD)=~s/.*:://; return if $field eq 'DESTROY'; $self->{$field} }
  sub get { $_[0]->{$_[1]} }
  sub cust_pkg_discount_active { @{$_[0]->{discounts}||[]} }
  sub part_pkg_discount { @{$_[0]->{term_discounts}||[]} }
  sub cust_pkg_detail { @{$_[0]->{details}||[]} }
  sub access_right { $_[0]->{$_[1]} }
  sub exists { $_[0]->{$_[1]} }
}
sub rec { EditRecord->new(@_) }
my $def=rec(freq=>'1',can_discount=>1,comment=>'Example');
my $pkg=rec(part_pkg=>$def,salesnum=>3,salesperson=>'Example salesperson',details=>[
  rec(detailtype=>'I',detail=>'Invoice line'),rec(detailtype=>'C',detail=>'Comment line'),
]);
my $u=rec(map {$_=>1} ('Change customer package','Discount customer package','Edit customer package invoice details','Edit customer package comments'));
my $conf=rec('invoice-unitprice'=>1);
sub output { Freeside::Admin::Package::package_edit_data($pkg,$u,$conf,$_[0]) }
my $d=output();
is_deeply([@{$d}{qw(can_add_discount can_change_quantity can_change_salesperson can_edit_invoice_details can_edit_comments)}],[1,1,1,1,1],'all eligible actions');
is_deeply($d->{invoice_details},['Invoice line'],'invoice details separate');
is_deeply($d->{comments},['Comment line'],'comments separate');
is($d->{salesperson},'Example salesperson','native salesperson shown');
is($d->{definition_comment},'Example','native package comment');
$conf->{'invoice-unitprice'}=0;
ok(!output()->{can_change_quantity},'quantity hidden when option disabled');
$conf->{'invoice-unitprice'}=1;
$def->{term_discounts}=[rec()];
ok(output()->{can_add_discount},'term discounts setting off does not block recurring discount');
$conf->{'part_pkg-term_discounts'}=1;
ok(!output()->{can_add_discount},'term discount prevents additional recurring discount when enabled');
$def->{term_discounts}=[];
ok(output()->{can_add_discount},'term setting enabled without definition discount allows custom discount');
ok(!output(1)->{can_add_discount},'scheduled change target cannot add recurring discount');
$def->{can_discount}=0;
ok(!output()->{can_add_discount},'non-discountable plan');
$def->{can_discount}=1;
$pkg->{main_pkgnum}=5;
is_deeply([@{output()}{qw(can_add_discount can_change_quantity can_change_salesperson can_edit_invoice_details can_edit_comments)}],[0,0,0,1,1],'supplemental package');
$pkg->{main_pkgnum}=0;
$pkg->{cancel}=100;
is_deeply([@{output()}{qw(can_add_discount can_change_quantity can_change_salesperson can_edit_invoice_details can_edit_comments)}],[0,0,0,0,1],'cancelled recurring package allows comments only');
$pkg->{cancel}=0;
$def->{freq}='0';
is_deeply([@{output()}{qw(setup_only can_add_discount can_change_quantity can_change_salesperson)}],[1,1,0,1],'one-time package permits setup discount and sales but not quantity');
$def->{term_discounts}=[rec()];
ok(!output()->{can_add_discount},'one-time definition discount blocks another even with term option off');
$def->{term_discounts}=[];
$def->{freq}='1';
$pkg->{discounts}=[rec(discount=>rec(description=>'10% for 3 months',months=>3),months_used=>1.25),
 rec(discount=>rec(description=>'Permanent',months=>0),months_used=>0)];
$d=output();
is_deeply($d->{discounts},[{description=>'10% for 3 months',remaining_months=>1.75},{description=>'Permanent',remaining_months=>undef}],'existing active discounts and remaining months');
ok(!$d->{can_add_discount} && $d->{can_remove_discount},'existing discounts suppress Add; removal display permission only');
$u=rec();
$d=output();
is_deeply([@{$d}{qw(can_add_discount can_remove_discount can_change_quantity can_change_salesperson can_edit_invoice_details can_edit_comments)}],[0,0,0,0,0,0],'no management rights means no controls');
is(scalar @{$d->{discounts}},2,'existing discounts visible to scoped customer viewer');
is_deeply($d->{comments},['Comment line'],'existing comments visible as in legacy');
done_testing;
