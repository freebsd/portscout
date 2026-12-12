use strict;
use warnings;
use Test::More;
use HTTP::Response;
use JSON qw(encode_json);
use URI;
use Portscout::SiteHandler;

my $site = URI->new('https://cpan.metacpan.org/modules/by-module/ExtUtils/');
my $handler = Portscout::SiteHandler->FindHandler($site);
isa_ok($handler, 'Portscout::SiteHandler::CPAN');
ok($handler->CanHandle('https://cpan.metacpan.org/authors/id/B/BI/BINGOS/'), 'author path');
ok(!$handler->CanHandle('https://www.cpan.org/modules/by-module/ExtUtils/'),
   'other mirrors keep directory scanning');
ok(!$handler->CanHandle('https://cpan.metacpan.org/src/'), 'unrelated directory');

my $dist = 'ExtUtils-MakeMaker';
my $port = { distname => "$dist-7.76", ver => '7.76' };
my $url = "https://cpan.metacpan.org/authors/id/B/BI/BINGOS/$dist-7.78.tar.gz";
my %release = (distribution => $dist, maturity => 'released',
               status => 'latest', download_url => $url);
my $data = encode_json(\%release);
my @files;
{
	no warnings 'redefine';
	local *LWP::UserAgent::get = sub {
		my ($ua, $query) = @_;
		return HTTP::Response->new(404) unless defined $data
		    && $query eq "https://fastapi.metacpan.org/v1/release/$dist";
		return HTTP::Response->new(200, 'OK', [], $data);
	};
	ok($handler->GetFiles($site, $port, \@files), 'query by distribution');
	is_deeply(\@files, [$url], 'actual archive URL including author directory');
	@files = ();
	$port->{distname} = "$dist-v7.76";
	$data = encode_json({ %release, maturity => 'developer' });
	ok($handler->GetFiles($site, $port, \@files), 'handle a v-prefixed version');
	$data = encode_json({ %release, status => 'backpan' });
	$handler->GetFiles($site, $port, \@files);
	is_deeply(\@files, [], 'skip developer and archived releases');

	$data = encode_json({ %release, distribution => 'ExtUtils' });
	ok(!$handler->GetFiles($site, $port, \@files), 'wrong distribution');
	$data = 'invalid';
	ok(!$handler->GetFiles($site, $port, \@files), 'invalid JSON');
	undef $data;
	ok(!$handler->GetFiles($site, $port, \@files), 'HTTP error');
}

done_testing();
