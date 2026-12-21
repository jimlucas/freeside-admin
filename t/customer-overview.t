use strict;
use warnings;
use Test::More;
use FindBin;
BEGIN {
  for my $module (qw(FS/contact.pm FS/contact_email.pm FS/contact_phone.pm)) {
    $INC{$module}=1;
  }
}
use lib "$FindBin::Bin/../lib";
use Freeside::Admin::Contact;
{ package TestRecord;
  our $AUTOLOAD;
  sub new { my ($class,%fields)=@_; bless \%fields,$class }
  sub AUTOLOAD {
    my ($self)=@_; (my $field=$AUTOLOAD)=~s/.*:://;
    return if $field eq 'DESTROY';
    return $self->{$field};
  }
  sub get { $_[0]->{$_[1]} }
  sub contact_email { @{$_[0]->{contact_email}||[]} }
  sub contact_phone { @{$_[0]->{contact_phone}||[]} }
  sub cust_contact { @{$_[0]->{cust_contact}||[]} }
  sub invoicing_list_emailonly { @{$_[0]->{invoicing_list_emailonly}||[]} }
}
sub rec { TestRecord->new(@_) }
my $enabled=rec(
  contactnum=>21,firstlast=>'Jane Example',contact_classname=>'Technical',
  selfservice_access=>'Y',
  contact_email=>[rec(emailaddress=>'jane\@example.test')],
  contact_phone=>[rec(countrycode=>'1',phonenum=>'8145550101',extension=>'25')],
);
my $disabled=rec(
  contactnum=>22,firstlast=>'John Example',contact_classname=>'Billing',
  selfservice_access=>'',
  contact_email=>[rec(emailaddress=>'billing\@example.test')],
  contact_phone=>[],
);
my $customer=rec(
  contact=>'Primary Contact',daytime=>'8145550000',night=>'',mobile=>'',fax=>'',
  invoicing_list_emailonly=>['billing\@example.test'],
  cust_contact=>[$enabled,$disabled],
);
my $data=Freeside::Admin::Contact::contacts($customer);
is_deeply(
  $data->{contacts}[0],
  {id=>21,name=>'Jane Example',class=>'Technical',
   emails=>['jane\@example.test'],
   phones=>[{countrycode=>'1',number=>'8145550101',extension=>'25'}],
   selfservice=>1,invoice=>0,message=>undef},
  'enabled contact includes stable ID and compact contact fields',
);
is($data->{contacts}[1]{selfservice},0,'disabled self-service retained');
is($data->{contacts}[1]{invoice},1,'invoice destination matching preserved');
is_deeply($data->{account}{phones},[{type=>'daytime',number=>'8145550000'}],'primary account phone unchanged');
done_testing;
