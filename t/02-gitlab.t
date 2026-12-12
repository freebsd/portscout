use strict;
use warnings;
use Test::More;
use HTTP::Response;
use JSON qw(encode_json);
use URI;
use Portscout::SiteHandler;

my $project = 'group/subgroup/example';
my $site = "https://gitlab.com/$project/-";
my $api = 'https://gitlab.com/api/v4/projects/group%2Fsubgroup%2Fexample';
my $raw = URI->new("$site/raw/v1.0/");
my $archive = URI->new("$site/archive/v1.0/");
my $handler = Portscout::SiteHandler->FindHandler($raw);
isa_ok($handler, 'Portscout::SiteHandler::GitLab');
ok($handler->CanHandle($archive), 'archive site');
ok(!$handler->CanHandle('https://gitlab.com/group/example/-/packages/'), 'unrelated URL');
ok(!$handler->CanHandle('https://example.org/group/example/-/archive/v1.0/'),
   'do not query GitLab.com for other hosts');

my %responses;
my @files;
{
	no warnings 'redefine';
	local *LWP::UserAgent::get = sub {
		my ($ua, $url) = @_;
		return HTTP::Response->new(404) unless exists $responses{$url};
		return HTTP::Response->new(200, 'OK', [], $responses{$url});
	};

	$responses{"$api/releases"} = encode_json([
		{ assets => { sources => [
			{ url => "$site/archive/v1.1/example-v1.1.tar.bz2" },
			{ url => "https://gitlab.com/other/project/-/archive/v2/project-v2.zip" },
		] } },
		{ upcoming_release => 1, assets => { sources => [
			{ url => "$site/archive/v2/example-v2.tar.bz2" },
		] } },
	]);
	ok($handler->GetFiles($raw, {}, \@files), 'fetch releases from raw site');
	is_deeply(\@files, ["/$project/-/archive/v1.1/example-v1.1.tar.bz2"],
	          'only published source archives, with absolute paths');

	@files = ();
	$responses{"$api/releases"} = '[]';
	$responses{"$api/repository/tags"} = '[{"name":"v1.2"},{"name":"branch/v1.3"}]';
	ok($handler->GetFiles($archive, {}, \@files), 'fall back to tags');
	is_deeply(\@files, ["/$project/-/archive/v1.2/example-v1.2.tar.bz2"],
	          'tag archive matches USE_GITLAB');

	$responses{"$api/releases"} = 'invalid';
	ok(!$handler->GetFiles($raw, {}, \@files), 'reject invalid JSON');
	delete $responses{"$api/releases"};
	ok(!$handler->GetFiles($raw, {}, \@files), 'handle HTTP errors');
}

done_testing();
