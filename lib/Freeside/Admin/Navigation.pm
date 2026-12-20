package Freeside::Admin::Navigation;
use strict;
use warnings;

# Freeside 3: httemplate/pref/pref.html and elements/menu.html.
sub preferences {
  my ($u,$conf)=@_;
  my $position=$u->option('menu_position') || 'top';
  $position='top' unless $position eq 'left' || $position eq 'top';
  my @menu;
  for my $line (split /\n/, ($conf->config('menu-prepend_links') || '')) {
    next unless $line =~ /^\s*(\S+)\s+(.*?)(\s*\(([^)]*)\))?$/;
    my ($url,$label,$tooltip)=($1,$2,$4);
    # Do not execute configured scripts or ambiguous relative URLs.
    next unless $url =~ m{\Ahttps?://}i || $url =~ m{\A/(?![/\\])};
    next if $url =~ /[\\\x00-\x20]/;
    push @menu,{label=>$label,url=>$url,tooltip=>$tooltip||''};
  }
  if ($u->access_right('View customer')) {
    push @menu,{label=>'Billing Main',url=>'#dashboard'};
    my @customers;
    push @customers,{label=>'List customers',url=>'#customers'}
      if $u->access_right('List all customers');
    push @customers,{label=>'Advanced customer reports',url=>'#advanced-customers'}
      if $u->access_right('Advanced customer search')
      && ($u->access_right('List customers') || $u->access_right('List all customers'));
    push @menu,{label=>'Reports',children=>[{label=>'Customers',children=>\@customers}]}
      if @customers;
  }
  return {menu_position=>$position,menu=>\@menu};
}
1;
