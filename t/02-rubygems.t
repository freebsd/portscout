use strict;
use warnings;
use Test::More;
use HTTP::Response;
use JSON qw(encode_json);
use URI;
use Portscout::SiteHandler;

my $site = URI->new('https://rubygems.org/downloads/');
my $handler = Portscout::SiteHandler->FindHandler($site);
isa_ok($handler, 'Portscout::SiteHandler::RubyGems');
ok($handler->CanHandle('https://rubygems.org/gems/'), 'alternate gem directory');
ok(!$handler->CanHandle('https://rubygems.org/gems/rake/'), 'leave project pages alone');
ok(!$handler->CanHandle('https://example.org/downloads/'), 'unrelated host');

my $port = { distname => 'test-2-gem-1.0', ver => '1.0' };
my $data = encode_json([
	{ number => '1.1', platform => 'ruby' },
	{ number => '1.2', platform => 'ruby', prerelease => 1 },
	{ number => '1.3', platform => 'x86_64-linux' },
	{ number => '1.4', platform => 'java' },
	{ number => '1.5', platform => 'ruby' },
	{ number => '1.6/extra', platform => 'ruby' },
]);
my @files;
{
	no warnings 'redefine';
	local *LWP::UserAgent::get = sub {
		my ($ua, $url) = @_;
		return HTTP::Response->new(404) unless defined $data
		    && $url eq 'https://rubygems.org/api/v1/versions/test-2-gem.json';
		return HTTP::Response->new(200, 'OK', [], $data);
	};
	ok($handler->GetFiles($site, $port, \@files), 'query by full gem name');
	is_deeply(\@files, ['test-2-gem-1.1.gem', 'test-2-gem-1.5.gem'],
	          'all stable generic builds');
	@files = ();
	$port->{distname} .= '-x86_64-linux';
	ok($handler->GetFiles($site, $port, \@files), 'platform-specific port');
	is_deeply(\@files, ['test-2-gem-1.3-x86_64-linux.gem'], 'same platform only');

	$data = 'invalid';
	ok(!$handler->GetFiles($site, $port, \@files), 'invalid JSON');
	undef $data;
	ok(!$handler->GetFiles($site, $port, \@files), 'HTTP error');
}

done_testing();
