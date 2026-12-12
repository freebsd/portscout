use strict;
use warnings;
use Test::More;
use HTTP::Response;
use JSON qw(encode_json);
use URI;
use Portscout::SiteHandler;

my $site = URI->new('https://hackage.haskell.org/package/');
my $handler = Portscout::SiteHandler->FindHandler($site);
isa_ok($handler, 'Portscout::SiteHandler::Hackage');
ok($handler->CanHandle('http://hackage.haskell.org/package/'), 'HTTP mirror');
ok(!$handler->CanHandle('https://hackage.haskell.org/packages/'), 'different path');
ok(!$handler->CanHandle('https://example.org/package/'), 'unrelated host');

my $dist = 'pandoc-cli-3.13';
my $files = "$dist/$dist.tar.gz $dist/revision/1.cabal Glob-0.10/Glob-0.10.tar.gz";
my $port = { ver => '3.13', distname => 'pandoc-3.13', distfiles => $files };
my $data = encode_json({
	'3.14' => 'normal', '3.15' => 'deprecated', '3.16' => 'unpreferred',
	'invalid' => 'normal',
});
my (@files, @requests);
{
	no warnings 'redefine';
	local *LWP::UserAgent::get = sub {
		my ($ua, $url) = @_;
		push @requests, $url;
		return HTTP::Response->new(404) unless defined $data;
		return HTTP::Response->new(200, 'OK', [], $data);
	};
	{
		local $port->{distfiles} = $port->{distfiles};
		ok($handler->GetFiles($site, $port, \@files), 'check main package');
		is($port->{distfiles}, "$dist.tar.gz", 'match just the main basename');
	}
	is_deeply(\@files, ['https://hackage.haskell.org/package/pandoc-cli-3.14/pandoc-cli-3.14.tar.gz'],
	          'preferred release with the new version in both path components');

	my $other = { ver => '1.0', distfiles => 'Glob-0.10/Glob-0.10.tar.gz other-1.0.tar.gz' };
	ok(!$handler->GetFiles($site, $other, \@files), 'skip dependency-only site');
	is_deeply(\@requests, ['https://hackage.haskell.org/package/pandoc-cli.json'],
	          'one request using the Hackage distribution name');

	$data = 'invalid';
	ok(!$handler->GetFiles($site, $port, \@files), 'invalid JSON');
	undef $data;
	ok(!$handler->GetFiles($site, $port, \@files), 'HTTP error');
}

done_testing();
