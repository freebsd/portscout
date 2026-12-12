package Portscout::SiteHandler::Forgejo;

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
	return bless { name => 'Forgejo' }, shift;
}

my $site_url = qr{^https://codeberg\.org/([\w.-]+)/([\w.-]+)/
	(?:(releases/download)/[^/?\#]+/|
	   archive/(?:([\w.+-]+)\.(tar\.gz|zip)(?:\?[^#]*)?)?)$}x;

sub CanHandle
{
	my ($self, $url) = @_;
	return scalar($url =~ $site_url);
}

# Portscout checks one URL per host.  USE_FORGEJO can list dependency
# archives first, so identify the main project by its local DISTNAME.
sub _project
{
	my ($site, $port) = @_;
	my $dist = $port->{distname} || '';
	return ($site =~ $site_url) unless $dist =~ /_FJ\d+$/;

	foreach my $url (split ' ', ($port->{mastersites} || $site)) {
		my @parts = $url =~ $site_url or next;
		my ($owner, $repo, $assets, $tag) = @parts;
		next unless defined $tag;
		return @parts if $dist =~ /^\Q$owner-$repo-$tag\E_FJ\d+$/;
	}
	return;
}

sub GetFiles
{
	my ($self, $site, $port, $files) = @_;
	my ($owner, $repo, $assets, $tag, $suffix) = _project($site, $port)
		or return 0;
	my $project = "$owner/$repo";
	my $base = "https://codeberg.org/$project";

	# The ?dummy=/ suffix lets ports rename an archive when fetching it.
	# Match the remote filename so the update links to the actual tag.
	if (defined $tag) {
		return 0 unless defined $port->{ver} && index($tag, $port->{ver}) >= 0;
		$port->{distfiles} = "$tag.$suffix";
	}

	my $ua = LWP::UserAgent->new(agent => USER_AGENT,
	                             timeout => $settings{http_timeout});
	my $endpoint = $assets ? 'releases' : 'tags';
	my $response = $ua->get("https://codeberg.org/api/v1/repos/$project/$endpoint");
	return 0 unless $response->is_success;
	my $items = eval { decode_json($response->content) };
	return 0 unless ref $items eq 'ARRAY';

	foreach my $item (@$items) {
		next unless ref $item eq 'HASH';
		if ($assets) {
			next if $item->{draft} || $item->{prerelease};
			next unless ref $item->{assets} eq 'ARRAY';
			foreach my $asset (@{$item->{assets}}) {
				next unless ref $asset eq 'HASH';
				my $url = $asset->{browser_download_url} || next;
				push @$files, $url
					if $url =~ m{^\Q$base\E/releases/download/[^/?#]+/[^/?#]+$}i;
			}
		} else {
			foreach my $field (qw(tarball_url zipball_url)) {
				my $url = $item->{$field} || next;
				push @$files, $url
					if $url =~ m{^\Q$base\E/archive/[^/?#]+$}i;
			}
		}
	}
	return 1;
}

1;
