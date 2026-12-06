package Freeside::Admin::Contact;
use strict;
use warnings;
use FS::contact;
use FS::cust_contact;
use FS::contact_email;
use FS::contact_phone;
use FS::Record qw(qsearch);
sub contacts {
  my ($r)=@_;
  my @contacts;
  for my $cc ($r->cust_contact) {
    my $c=$cc->contact or next;
    my @emails=map { $_->emailaddress } qsearch('contact_email',{contactnum=>$c->contactnum});
    my @phones=map { +{number=>$_->phonenum,countrycode=>$_->countrycode,extension=>$_->extension} } qsearch('contact_phone',{contactnum=>$c->contactnum});
    push @contacts,{name=>$c->firstlast,class=>$cc->contact_classname,emails=>\@emails,phones=>\@phones,selfservice=>$cc->selfservice_access eq 'Y'?1:0,invoice=>$cc->invoice_dest eq 'Y'?1:0,message=>$cc->message_dest eq 'Y'?1:0};
  }
  return {contacts=>\@contacts,account=>{name=>$r->contact,phones=>[map {+{type=>$_,number=>$r->get($_)}} grep {$r->get($_)} qw(daytime night mobile fax)],emails=>[$r->invoicing_list_emailonly]}};
}
1;
