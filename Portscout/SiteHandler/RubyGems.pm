package Portscout::SiteHandler::RubyGems;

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
	return bless { name => 'RubyGems' }, shift;
}

sub CanHandle
{
	my ($self, $url) = @_;
	return scalar($url =~ m{^https?://rubygems\.org/(?:downloads|gems)/$});
}

sub GetFiles
{
	my ($self, $site, $port, $files) = @_;
	my $version = $port->{ver};
	return 0 unless defined $version && defined $port->{distname};
	my ($name, $platform) = $port->{distname} =~
		/^([\w.-]+)-\Q$version\E(?:-([\w.-]+))?$/ or return 0;
	$platform ||= 'ruby';

	my $ua = LWP::UserAgent->new(agent => USER_AGENT,
	                             timeout => $settings{http_timeout});
	my $response = $ua->get("https://rubygems.org/api/v1/versions/$name.json");
	return 0 unless $response->is_success;

	my $versions = eval { decode_json($response->content) };
	return 0 unless ref $versions eq 'ARRAY';

	# Unqualified gem filenames refer to the generic Ruby platform.
	# Keep native builds out of the version captured by FindNewestFile.
	my $suffix = $platform eq 'ruby' ? '' : "-$platform";
	foreach my $gem (@$versions) {
		next unless ref $gem eq 'HASH';
		next if $gem->{prerelease};
		next unless ($gem->{platform} || '') eq $platform;
		my $number = $gem->{number};
		next unless defined $number && $number =~ /^\d+(?:\.\d+)*$/;
		push @$files, "$name-$number$suffix.gem";
	}
	return 1;
}

1;
