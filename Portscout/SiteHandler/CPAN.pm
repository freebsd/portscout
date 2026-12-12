package Portscout::SiteHandler::CPAN;

require 5.006;

use strict;
use warnings;

use JSON qw(decode_json);
use LWP::UserAgent;

use Portscout::Config;
use Portscout::Const;

push @Portscout::SiteHandler::sitehandlers, __PACKAGE__;

sub new
{
	return bless { name => 'CPAN' }, shift;
}

# Handle the primary CPAN mirror.  Leave the other directory listings
# available if the API is unreachable or the port tracks an older branch.
sub CanHandle
{
	my ($self, $url) = @_;
	return scalar($url =~ m{^https?://cpan\.metacpan\.org/(?:modules/by-module|authors/id)/});
}

sub GetFiles
{
	my ($self, $site, $port, $files) = @_;
	my $version = $port->{ver};
	return 0 unless defined $version && defined $port->{distname};

	# The module directory and author do not identify the distribution.
	my ($dist) = $port->{distname} =~ /^([\w.-]+)-v?\Q$version\E$/ or return 0;
	my $ua = LWP::UserAgent->new(agent => USER_AGENT,
	                             timeout => $settings{http_timeout});
	my $response = $ua->get("https://fastapi.metacpan.org/v1/release/$dist");
	return 0 unless $response->is_success;

	my $release = eval { decode_json($response->content) };
	return 0 unless ref $release eq 'HASH';
	return 0 unless ($release->{distribution} || '') eq $dist;
	return 1 unless ($release->{maturity} || '') eq 'released';
	return 1 unless ($release->{status} || '') eq 'latest';

	my $url = $release->{download_url} || return 0;
	return 0 unless $url =~ m{^https://cpan\.metacpan\.org/authors/id/[^?#]+/\Q$dist\E-[^/?#]+$};
	push @$files, $url;
	return 1;
}

1;
