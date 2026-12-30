use strict;
use warnings;
use Test::More tests => 5;
use File::Temp qw(tempdir);
use Portscout::DataSrc::Ports;
use Portscout::Config;

my $root = tempdir(CLEANUP => 1);
local $settings{ports_dir} = $root;
my $source = Portscout::DataSrc::Ports->new;

ok($source->port_exists('textproc', 'example'), 'no local tree');
mkdir "$root/textproc" or die $!;
mkdir "$root/textproc/example" or die $!;
for my $file ("$root/Makefile", "$root/textproc/example/Makefile") {
	open my $fh, '>', $file or die $!;
	close $fh;
}

ok($source->port_exists('textproc', 'example'), 'present port');
unlink "$root/textproc/example/Makefile" or die $!;
ok(!$source->port_exists('textproc', 'example'), 'leftover directory');
rmdir "$root/textproc/example" or die $!;
ok(!$source->port_exists('textproc', 'example'), 'removed port');
ok(Portscout::DataSrc->port_exists('textproc', 'example'), 'other data sources');
