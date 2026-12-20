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
is(scalar @{Freeside::Admin::Navigation::preferences($u,$c)->{menu}[1]{children}[0]{children}},2,'nested authorized reports');
$c->{links}="https://example.org Example\njavascript:alert(1) Unsafe";
is(Freeside::Admin::Navigation::preferences($u,$c)->{menu}[0]{label},'Example','configured link first');
is(scalar @{Freeside::Admin::Navigation::preferences($u,$c)->{menu}},3,'script link excluded');
done_testing;
