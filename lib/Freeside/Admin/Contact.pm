package Freeside::Admin::Contact;
use strict;
use warnings;
use FS::contact;
use FS::contact_email;
use FS::contact_phone;
use FS::Record qw(qsearch);
my $association_model = eval { require FS::cust_contact; 1 };
die $@ if !$association_model && $@ !~ /Can't locate FS\/cust_contact\.pm in \@INC/;
sub contacts {
  my ($r)=@_;
  my @contacts;
  my @pairs = $association_model
    ? map { [$_->contact,$_] } $r->cust_contact
    : map { [$_,$_] } qsearch('contact',{custnum=>$r->custnum});
  for my $pair (@pairs) {
    my ($c,$cc)=@$pair;
    next unless $c;
    my @emails=map { $_->emailaddress } qsearch('contact_email',{contactnum=>$c->contactnum});
    my @phones=map { +{number=>$_->phonenum,countrycode=>$_->countrycode,extension=>$_->extension} } qsearch('contact_phone',{contactnum=>$c->contactnum});
    my $class=$association_model ? $cc->contact_classname : '';
    push @contacts,{name=>join(' ',grep {length} ($c->first||'', $c->last||'')),class=>$class,emails=>\@emails,phones=>\@phones,selfservice=>($cc->get('selfservice_access')||'') eq 'Y'?1:0,invoice=>$association_model?(($cc->get('invoice_dest')||'') eq 'Y'?1:0):undef,message=>$association_model?(($cc->get('message_dest')||'') eq 'Y'?1:0):undef};
  }
  return {contacts=>\@contacts,account=>{name=>$r->contact,phones=>[map {+{type=>$_,number=>$r->get($_)}} grep {$r->get($_)} qw(daytime night mobile fax)],emails=>[$r->invoicing_list_emailonly]}};
}
1;
