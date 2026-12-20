package Freeside::Admin::Navigation;
use strict;
use warnings;

# Freeside 3: httemplate/pref/pref.html and elements/menu.html.
sub preferences {
  my ($u,$conf,$reports)=@_;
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
    push @menu,{label=>'Customers',url=>'#customers'}
      if $u->access_right('List all customers');
  }
  push @menu,$reports if $reports;
  return {menu_position=>$position,menu=>\@menu};
}
1;
