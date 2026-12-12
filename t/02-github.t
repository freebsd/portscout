use strict;
use warnings;
use Test::More;
use HTTP::Response;
use JSON qw(encode_json);
use URI;
use Portscout::SiteHandler;

my $api = 'https://api.github.com/repos/example/tool';
my $assets = 'https://github.com/example/tool/releases/download';
my $site = URI->new("$assets/v1.0/");
my $source = URI->new('https://codeload.github.com/example/tool/tar.gz/v1.0');
my $handler = Portscout::SiteHandler->FindHandler($site);
isa_ok($handler, 'Portscout::SiteHandler::GitHub');
ok($handler->CanHandle($source), 'still handles codeload');
ok(!$handler->CanHandle('https://github.com/example/tool/releases/'), 'leave index alone');
ok(!$handler->CanHandle('https://example.com/example/tool/releases/download/v1.0/'),
   'only GitHub');

my %responses;
my (@files, @requests);
{
	no warnings 'redefine';
	local *LWP::UserAgent::request = sub {
		my ($ua, $request) = @_;
		my $url = $request->uri;
		push @requests, "$url";
		return HTTP::Response->new(404) unless exists $responses{$url};
		return HTTP::Response->new(200, 'OK', [], $responses{$url});
	};

	my $jar = "$assets/v1.1/tool-1.1.jar";
	my $nightly = "$assets/nightly/tool-20261212.tar.gz";
	$responses{"$api/releases"} = encode_json([
		{ tarball_url => "$api/tarball/v1.1", assets => [
			{ browser_download_url => $jar }, { url => "$api/releases/assets/1" },
		] },
		{ draft => 1, assets => [{ browser_download_url => "$assets/v2/tool-2.jar" }] },
		{ prerelease => 1, tag_name => 'nightly',
		  assets => [{ browser_download_url => $nightly }] },
	]);
	ok($handler->GetFiles($site, {}, \@files), 'fetch assets');
	is_deeply(\@files, [$jar], 'published download URL only');

	@files = ();
	$handler->GetFiles("$assets/nightly/", {}, \@files);
	ok(grep($_ eq $nightly, @files), 'explicitly tracked nightly asset');

	@files = ();
	$handler->GetFiles($source, {}, \@files);
	is_deeply(\@files, ["$api/tarball/v1.1"], 'codeload uses source archives');

	@files = @requests = ();
	$responses{"$api/releases"} = '[]';
	$responses{"$api/tags"} = encode_json([{ tarball_url => "$api/tarball/v1.2" }]);
	ok($handler->GetFiles($site, {}, \@files), 'empty releases');
	is_deeply(\@requests, ["$api/releases"], 'no tag lookup for uploaded files');
	$handler->GetFiles($source, {}, \@files);
	is_deeply(\@files, ["$api/tarball/v1.2"], 'codeload falls back to tags');

	$responses{"$api/releases"} = 'invalid';
	ok(!$handler->GetFiles($site, {}, \@files), 'invalid JSON');
	delete $responses{"$api/releases"};
	ok(!$handler->GetFiles($site, {}, \@files), 'HTTP error');
}
done_testing();
