use strict;
use warnings;
use Test::More;
use HTTP::Response;
use JSON qw(encode_json);
use URI;
use Portscout::SiteHandler;

my $base = 'https://codeberg.org/example/tool';
my $api = 'https://codeberg.org/api/v1/repos/example/tool';
my $archive = URI->new("$base/archive/v1.0.tar.gz?dummy=/");
my $assets = "$base/releases/download";
my $handler = Portscout::SiteHandler->FindHandler($archive);
isa_ok($handler, 'Portscout::SiteHandler::Forgejo');
ok($handler->CanHandle("$base/archive/"), 'plain archive directory');
ok($handler->CanHandle("$assets/v1.0/"), 'uploaded assets');
ok(!$handler->CanHandle("$base/raw/commit/abcd/"), 'leave raw URLs alone');

my $dep = 'https://codeberg.org/other/lib/archive/v0.5.tar.gz?dummy=/';
my $port = {
	ver => '1.0', distname => 'example-tool-v1.0_FJ0',
	distfiles => 'lib-0.5.tar.gz example-tool-v1.0_FJ0.tar.gz',
	mastersites => "$dep $archive",
};
my $tar = "$base/archive/v1.1.tar.gz";
my $zip = "$base/archive/v1.1.zip";
my $asset = "$assets/v1.1/tool-1.1.tar.gz";
my %responses = (
	"$api/tags" => encode_json([
		{ tarball_url => $tar, zipball_url => $zip },
		{ tarball_url => 'https://codeberg.org/other/lib/archive/v2.0.tar.gz' },
	]),
	"$api/releases" => encode_json([
		{ assets => [{ browser_download_url => $asset }] },
		{ draft => 1, assets => [{ browser_download_url => "$assets/v2/tool-2.zip" }] },
		{ prerelease => 1, assets => [{ browser_download_url => "$assets/v3/tool-3.zip" }] },
	]),
);
my (@files, @requests);
{
	no warnings 'redefine';
	local *LWP::UserAgent::get = sub {
		my ($ua, $url) = @_;
		push @requests, $url;
		return HTTP::Response->new(404) unless exists $responses{$url};
		return HTTP::Response->new(200, 'OK', [], $responses{$url});
	};

	ok($handler->CanHandle($archive), 'recognize Codeberg without a version request');
	ok(!$handler->CanHandle('https://github.com/a/b/releases/download/v1/'),
	   'leave GitHub assets alone');
	ok(!$handler->CanHandle('https://gitlab.example.org/a/b/-/archive/v1.tar.gz?dummy=/'),
	   'leave GitLab archives alone');
	is_deeply(\@requests, [], 'no version requests for Codeberg, GitHub or GitLab');

	my $other = 'https://example.org/a/b/archive/';
	ok(!$handler->CanHandle($other), 'unrelated archive directory');
	$responses{'https://example.org/api/forgejo/v1/version'} = '<html></html>';
	ok(!$handler->CanHandle($other), 'ignore HTML returned with status 200');
	$responses{'https://example.org/api/forgejo/v1/version'} = '{}';
	ok(!$handler->CanHandle($other), 'require a Forgejo version');

	ok($handler->GetFiles($dep, $port, \@files), 'main project follows a dependency');
	is($port->{distfiles}, 'v1.0.tar.gz', 'match remote name for USE_FORGEJO');
	is_deeply(\@files, [$tar, $zip], 'archive URLs for this project only');

	@files = ();
	my $legacy = { ver => '1.0', distfiles => 'tool-1.0.tar.gz' };
	ok($handler->GetFiles($archive, $legacy, \@files), 'manually renamed archive');
	is($legacy->{distfiles}, 'v1.0.tar.gz', 'use remote filename');
	ok(!$handler->GetFiles($dep, $legacy, \@files), 'skip unrelated tag');

	@files = ();
	ok($handler->GetFiles("$assets/v1.0/", {}, \@files), 'release downloads');
	is_deeply(\@files, [$asset], 'only stable release assets');
	$responses{"$api/releases"} = 'invalid';
	ok(!$handler->GetFiles("$assets/v1.0/", {}, \@files), 'invalid JSON');
	delete $responses{"$api/releases"};
	ok(!$handler->GetFiles("$assets/v1.0/", {}, \@files), 'HTTP error');

	my $root = 'https://git.example.org:8443/apps/forge';
	my $version = "$root/api/forgejo/v1/version";
	my $repo = "$root/example/tool";
	my $endpoint = "$root/api/v1/repos/example/tool";
	my $site = URI->new("$repo/archive/v1.0.tar.gz?dummy=/");
	my $download = "$repo/releases/download/v1.1/tool-1.1.tar.gz";
	my $remote = "$repo/archive/v1.1.tar.gz";
	$responses{$version} = '{"version":"17.0.3+gitea-1.22.0"}';
	$responses{"$endpoint/tags"} = encode_json([
		{ tarball_url => $remote, zipball_url => $zip },
		{ tarball_url => "https://git.example.org:8443/example/tool/archive/v2.tar.gz" },
	]);
	$responses{"$endpoint/releases"} = encode_json([
		{ assets => [{ browser_download_url => $download },
		             { browser_download_url => $asset }] },
	]);

	@requests = @files = ();
	my $forge = Portscout::SiteHandler->FindHandler($site);
	isa_ok($forge, 'Portscout::SiteHandler::Forgejo');
	my $hosted = { %$port, mastersites => "$archive $site" };
	ok($forge->GetFiles($site, $hosted, \@files), 'self-hosted USE_FORGEJO archive');
	is_deeply(\@files, [$remote], 'only accept downloads from this instance and path');

	@files = ();
	my $release = "$repo/releases/download/v1.0/";
	ok($forge->CanHandle($release), 'self-hosted release downloads');
	ok($forge->GetFiles($release, {}, \@files), 'get uploaded assets');
	is_deeply(\@files, [$download], 'ignore assets hosted elsewhere');
	is_deeply(\@requests, [$version, "$endpoint/tags", "$endpoint/releases"],
	          'check version once and preserve port and prefix on each request');
}

done_testing();
