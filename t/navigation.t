use strict;
use warnings;
use Test::More;
use lib 'lib';
use Freeside::Admin::Navigation;
{ package LocalUser; sub option { $_[0]{position} } sub access_right { $_[0]{rights}{$_[1]} } }
{ package LocalConf; sub config { $_[0]{links} } }
my $u=bless {rights=>{}},'LocalUser';
my $c=bless {},'LocalConf';
is(Freeside::Admin::Navigation::preferences($u,$c)->{menu_position},'top','default');
$u->{position}='left';
is(Freeside::Admin::Navigation::preferences($u,$c)->{menu_position},'left','left preference');
$u->{position}='invalid';
is(Freeside::Admin::Navigation::preferences($u,$c)->{menu_position},'top','invalid fallback');
is_deeply(Freeside::Admin::Navigation::preferences($u,$c)->{menu},[],'no customer permission');
$u->{rights}={'View customer'=>1,'List all customers'=>1,'Advanced customer search'=>1};
my $reports={label=>'Reports',children=>[{label=>'Customers',children=>[{label=>'Advanced customer reports',url=>'#advanced-customers'}]}]};
is_deeply(Freeside::Admin::Navigation::preferences($u,$c,$reports)->{menu},[
 {label=>'Billing Main',url=>'#dashboard'},{label=>'Customers',url=>'#customers'},$reports
],'customer navigation and supplied report tree');
my $report_only=bless {rights=>{}},'LocalUser';
is_deeply(Freeside::Admin::Navigation::preferences($report_only,$c,$reports)->{menu},[$reports],'reports independent of customer rights');
$c->{links}="https://example.org Example\njavascript:alert(1) Unsafe";
is(Freeside::Admin::Navigation::preferences($u,$c)->{menu}[0]{label},'Example','configured link first');
is(scalar @{Freeside::Admin::Navigation::preferences($u,$c)->{menu}},3,'script link excluded');
done_testing;
