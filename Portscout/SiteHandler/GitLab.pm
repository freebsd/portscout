package Portscout::SiteHandler::GitLab;

require 5.006;

use strict;
use warnings;

use JSON qw(decode_json);
use LWP::UserAgent;
use URI::Escape qw(uri_escape);

use Portscout::Config;
use Portscout::Const;

push @Portscout::SiteHandler::sitehandlers, __PACKAGE__;

# Portscout checks one URL per host.  Go ports may list the raw go.mod
# before the archive for the same project.
my $project_url = qr{^https://gitlab\.com/([\w.-]+(?:/[\w.-]+)+)/-/(?:archive|raw)/[^/?#]+/};

sub new
{
	return bless { name => 'GitLab' }, shift;
}

sub CanHandle
{
	my ($self, $url) = @_;
	return scalar($url =~ $project_url);
}

sub _get_list
{
	my ($ua, $url) = @_;
	my $response = $ua->get($url);
	return unless $response->is_success;

	my $items = eval { decode_json($response->content) };
	return unless ref $items eq 'ARRAY';
	return if grep { ref $_ ne 'HASH' } @$items;
	return $items;
}

sub GetFiles
{
	my ($self, $url, $port, $files) = @_;
	my ($project) = $url =~ $project_url or return 0;

	my $ua = LWP::UserAgent->new(agent => USER_AGENT,
	                             timeout => $settings{http_timeout});
	my $api = 'https://gitlab.com/api/v4/projects/' . uri_escape($project);
	my $releases = _get_list($ua, "$api/releases") or return 0;

	# For projects without releases, use the tagged archive naming scheme
	# from USE_GITLAB in Mk/bsd.sites.mk.
	if (!@$releases) {
		my $tags = _get_list($ua, "$api/repository/tags") or return 0;
		my ($name) = $project =~ m{([^/]+)$};
		for my $tag (@$tags) {
			my $ref = $tag->{name};
			next unless defined $ref && $ref =~ /\A[\w.+-]+\z/;
			push @$files, "/$project/-/archive/$ref/$name-$ref.tar.bz2";
		}
		return 1;
	}

	# Keep the archive path so FindNewestFile can match the basename
	# against DISTFILES and report the URL for the new tag.
	for my $release (@$releases) {
		next if $release->{upcoming_release};
		next unless ref $release->{assets} eq 'HASH';
		my $sources = $release->{assets}{sources};
		next unless ref $sources eq 'ARRAY';
		for my $source (@$sources) {
			next unless ref $source eq 'HASH';
			my $archive = $source->{url} || next;
			push @$files, $1
				if $archive =~ m{^https://gitlab\.com(/\Q$project\E/-/archive/[^?#]+)};
		}
	}
	return 1;
}

1;
