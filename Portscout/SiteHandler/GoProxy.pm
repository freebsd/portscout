package Portscout::SiteHandler::GoProxy;

require 5.006;

use strict;
use warnings;

use LWP::UserAgent;

use Portscout::Config;
use Portscout::Const;

push @Portscout::SiteHandler::sitehandlers, __PACKAGE__;

sub new
{
	return bless { name => 'GoProxy' }, shift;
}

sub CanHandle
{
	my ($self, $url) = @_;
	return scalar($url =~ m{^https://proxy\.golang\.org/(?:[\w.!~-]+/)+\@v/$});
}

sub GetFiles
{
	my ($self, $site, $port, $files) = @_;
	my $version = $port->{ver};
	return 0 unless defined $version && defined $port->{distfiles};

	# FreeBSD's go.mk fetches the main module as v<version>.zip.
	# Avoid following a dependency or guessing between multiple modules.
	my @modules = grep { $self->CanHandle($_) } split ' ', ($port->{mastersites} || '');
	return 0 if @modules > 1;
	return 0 unless $port->{distfiles} =~ /(?:^|\s)v\Q$version\E(?:\+incompatible)?\.zip(?:\s|$)/;

	# Preserve the escaped module path, including ! for uppercase letters.
	my $ua = LWP::UserAgent->new(agent => USER_AGENT,
	                             timeout => $settings{http_timeout});
	my $response = $ua->get($site . 'list');
	return 0 unless $response->is_success;

	foreach my $line (split /\n/, $response->content) {
		my ($tag) = split ' ', $line;
		next unless defined $tag && $tag =~ /^v\d+\.\d+\.\d+(?:\+incompatible)?$/;
		push @$files, "$tag.zip";
	}
	return 1;
}

1;
