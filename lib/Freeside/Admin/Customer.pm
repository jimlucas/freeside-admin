package Freeside::Admin::Customer;
use strict;
use warnings;
use FS::cust_main;
use FS::cust_main_note;
use Freeside::Admin::Location;
use Freeside::Admin::Contact;
sub scoped {
  my ($u,$id)=@_;
  return unless defined($id) && $id =~ /\A[0-9]{1,10}\z/;
  my $scope=$u->agentnums_sql(table=>'cust_main');
  my ($allowed)=FS::UID::dbh()->selectrow_array("SELECT custnum FROM cust_main WHERE ($scope) AND custnum=?",undef,$id);
  return $allowed ? Freeside::Admin::Core::record($allowed) : undef;
}
sub workspace {
  my ($u,$id,$tab,$show)=@_;
  my $r=scoped($u,$id) or return;
  my $summary=Freeside::Admin::Core::summary($r);
  my $data;
  if ($tab eq 'overview') {
    my $contacts=Freeside::Admin::Contact::contacts($r);
    $data={
      agent=>$r->agent_name,class=>$r->classname,company=>$r->company,
      signup=>0+($r->signupdate||0),agent_id=>$r->agent_custid,
      billing=>Freeside::Admin::Location::serialize($r->bill_location),
      service=>Freeside::Admin::Location::serialize($r->ship_location),
      contact=>$r->contact,
      phones=>[map {+{type=>$_,number=>$r->get($_)}} grep {$r->get($_)} qw(daytime night mobile fax)],
      emails=>[$r->invoicing_list_emailonly],
      contacts=>$contacts->{contacts},
    };
  } elsif ($tab eq 'locations') { $data=Freeside::Admin::Location::locations($r,$show); }
  elsif ($tab eq 'notes') {
    $data={comments=>$r->comments,notes=>[map {+{id=>0+$_->notenum,date=>0+($_->_date||0),author=>$_->otaker,class=>$_->classname,comments=>$_->comments,sticky=>$_->sticky?1:0}} $r->notes(0)]};
  } elsif ($tab eq 'packages' || $tab eq 'services') { $data=Freeside::Admin::Core::customer($u,$id,$show?1:0); }
  else { $data={}; }
  return {summary=>$summary,data=>$data};
}
1;
