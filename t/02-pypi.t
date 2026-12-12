use strict;
use warnings;
use Test::More;
use HTTP::Response;
use JSON qw(encode_json);
use URI;
use Portscout::SiteHandler;

my $host = 'https://files.pythonhosted.org/packages';
my $site = URI->new("$host/source/P/Project_2.tools/");
my $handler = Portscout::SiteHandler->FindHandler($site);
isa_ok($handler, 'Portscout::SiteHandler::PyPI');
ok($handler->CanHandle('https://pypi.org/packages/source/t/twisted/'), 'PyPI mirror');
ok(!$handler->CanHandle('https://pypi.org/project/twisted/'), 'leave project pages alone');
ok(!$handler->CanHandle('https://example.org/packages/'), 'unrelated host');

sub archive {
	my ($name, @extra) = @_;
	return { filename => $name, url => "$host/aa/bb/hash/$name", @extra };
}

my $data = encode_json({ files => [
	archive('Project_2.tools-1.1.tar.gz', yanked => JSON::false),
	archive('Project_2.tools-1.2.zip'),
	archive('Project_2.tools-1.3.tar.gz', yanked => JSON::true),
	archive('Project_2.tools-1.4.tar.gz', yanked => 'broken'),
	archive('Project_2.tools-1.5.tar.gz', yanked => ''),
	archive('Project_2.tools-1.6-py3-none-any.whl'),
	archive('Project_2.tools-1.7.tar.gz', url => 'https://example.org/file'),
] });
my @files;
{
	no warnings 'redefine';
	local *LWP::UserAgent::get = sub {
		my ($ua, $url, %headers) = @_;
		return HTTP::Response->new(404) unless defined $data
		    && $url eq 'https://pypi.org/simple/project-2-tools/'
		    && $headers{Accept} eq 'application/vnd.pypi.simple.v1+json';
		return HTTP::Response->new(200, 'OK', [], $data);
	};
	ok($handler->GetFiles($site, {}, \@files), 'normalized Simple API query');
	is_deeply(\@files, ["$host/aa/bb/hash/Project_2.tools-1.1.tar.gz",
	                    "$host/aa/bb/hash/Project_2.tools-1.2.zip"],
	          'only non-yanked source downloads');
	my $port = { distname => 'project-2-tools-1.0', ver => '1.0' };
	my $old = 'https://pypi.python.org/packages/';
	ok($handler->CanHandle($old), 'legacy site');
	ok($handler->GetFiles($old, $port, \@files), 'digits in distribution name');
	ok(!$handler->GetFiles($old, {}, \@files), 'no package name');
	$data = 'invalid';
	ok(!$handler->GetFiles($site, {}, \@files), 'invalid JSON');
	undef $data;
	ok(!$handler->GetFiles($site, {}, \@files), 'HTTP error');
}
done_testing();
