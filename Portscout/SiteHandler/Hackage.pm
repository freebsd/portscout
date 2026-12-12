package Portscout::SiteHandler::Hackage;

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
	return bless { name => 'Hackage' }, shift;
}

sub CanHandle
{
	my ($self, $url) = @_;
	return scalar($url =~ m{^https?://hackage\.haskell\.org/package/$});
}

sub GetFiles
{
	my ($self, $site, $port, $files) = @_;
	my $version = $port->{ver};
	return 0 unless defined $version && defined $port->{distfiles};

	# cabal.mk puts the main Hackage archive first, followed by any
	# revisions and dependencies.  HACKAGE_DISTNAME can override DISTNAME.
	my ($dist, $package) = $port->{distfiles} =~
		m{^(([A-Za-z0-9-]+)-\Q$version\E)/\1\.tar\.gz(?:\s|$)} or return 0;

	my $ua = LWP::UserAgent->new(agent => USER_AGENT,
	                             timeout => $settings{http_timeout});
	my $base = 'https://hackage.haskell.org/package';
	my $response = $ua->get("$base/$package.json");
	return 0 unless $response->is_success;

	my $versions = eval { decode_json($response->content) };
	return 0 unless ref $versions eq 'HASH';

	# FindNewestFile compares basenames, but needs the full path for
	# the update link since the version also appears in the directory.
	$port->{distfiles} = "$dist.tar.gz";
	foreach my $v (keys %$versions) {
		next unless $v =~ /^\d+(?:\.\d+)*$/;
		next unless ($versions->{$v} || '') eq 'normal';
		push @$files, "$base/$package-$v/$package-$v.tar.gz";
	}
	return 1;
}

1;
