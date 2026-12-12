use strict;
use warnings;
use Test::More;
use HTTP::Response;
use URI;
use Portscout::SiteHandler;

my $site = URI->new('https://proxy.golang.org/github.com/!owner/project/v2/@v/');
my $handler = Portscout::SiteHandler->FindHandler($site);
isa_ok($handler, 'Portscout::SiteHandler::GoProxy');
ok(!$handler->CanHandle('https://proxy.golang.org/example.org/tool/'), 'require version directory');
ok(!$handler->CanHandle('https://example.org/github.com/owner/project/@v/'), 'unrelated site');

my $port = { ver => '2.0.0', distfiles => 'v2.0.0.mod v2.0.0.zip', mastersites => "$site" };
my $data = "v2.2.0\nv2.1.0\r\nv2.3.0-rc.1\nv2.0.1-20240101123456-abcdef012345\n"
         . "v2.4.0+incompatible\ninvalid\nv2.5.0/file\n";
my @files;
my $requests = 0;
{
	no warnings 'redefine';
	local *LWP::UserAgent::get = sub {
		my ($ua, $url) = @_;
		$requests++;
		return HTTP::Response->new(404) unless defined $data && $url eq $site . 'list';
		return HTTP::Response->new(200, 'OK', [], $data);
	};

	ok($handler->GetFiles($site, $port, \@files), 'use the escaped path verbatim');
	is_deeply(\@files, [qw(v2.2.0.zip v2.1.0.zip v2.4.0+incompatible.zip)],
	          'only stable module archives');
	my $deps = { %$port, distfiles => 'tool-2.0.0.tar.gz v1.0.0.zip' };
	ok(!$handler->GetFiles($site, $deps, \@files), 'skip dependency archive');
	$deps = { %$port, mastersites => "$site https://proxy.golang.org/example.org/dep/\@v/" };
	ok(!$handler->GetFiles($site, $deps, \@files), 'skip ambiguous module lists');
	is($requests, 1, 'no requests for dependencies');

	undef $data;
	ok(!$handler->GetFiles($site, $port, \@files), 'HTTP error');
}

done_testing();
