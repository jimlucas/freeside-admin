package Freeside::Admin::Contact;
use strict;
use warnings;
use FS::contact;
use FS::contact_email;
use FS::contact_phone;
sub contacts {
  my ($r)=@_;
  my @contacts;
  my %invoice=map {lc($_)=>1} $r->invoicing_list_emailonly;
  for my $c ($r->cust_contact) {
    my @emails=map { $_->emailaddress } $c->contact_email;
    my @phones=map { +{number=>$_->phonenum,countrycode=>$_->countrycode,extension=>$_->extension} } $c->contact_phone;
    push @contacts,{id=>0+$c->contactnum,name=>$c->firstlast,class=>$c->contact_classname,emails=>\@emails,phones=>\@phones,selfservice=>($c->selfservice_access||'') eq 'Y'?1:0,invoice=>(grep {$invoice{lc($_)}} @emails)?1:0,message=>undef};
  }
  return {contacts=>\@contacts,account=>{name=>$r->contact,phones=>[map {+{type=>$_,number=>$r->get($_)}} grep {$r->get($_)} qw(daytime night mobile fax)],emails=>[$r->invoicing_list_emailonly]}};
}
1;
