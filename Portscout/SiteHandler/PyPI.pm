#------------------------------------------------------------------------------
# Copyright (C) 2015, Jasper Lievisse Adriaanse <jasper@openbsd.org>
#
# Permission to use, copy, modify, and distribute this software for any
# purpose with or without fee is hereby granted, provided that the above
# copyright notice and this permission notice appear in all copies.
#
# THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES
# WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF
# MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR
# ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES
# WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN
# ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF
# OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.
#
#------------------------------------------------------------------------------

package Portscout::SiteHandler::PyPI;

use JSON qw(decode_json);
use LWP::UserAgent;

use Portscout::Const;
use Portscout::Config;

use strict;

require 5.006;


#------------------------------------------------------------------------------
# Globals
#------------------------------------------------------------------------------

push @Portscout::SiteHandler::sitehandlers, __PACKAGE__;

our %settings;


#------------------------------------------------------------------------------
# Func: new()
# Desc: Constructor.
#
# Args: n/a
#
# Retn: $self
#------------------------------------------------------------------------------

sub new
{
	my $self      = {};
	my $class     = shift;

	$self->{name} = 'PyPI';

	bless ($self, $class);
	return $self;
}


#------------------------------------------------------------------------------
# Func: CanHandle()
# Desc: Ask if this handler (package) can handle the given site.
#
# Args: $url - URL of site.
#
# Retn: $res - true/false.
#------------------------------------------------------------------------------

sub CanHandle
{
	my $self = shift;

	my ($url) = @_;

	return scalar($url =~ m{^https?://(?:pypi\.python\.org/|(?:pypi\.org|files\.pythonhosted\.org)/packages/)});
}


#------------------------------------------------------------------------------
# Func: GetFiles()
# Desc: Extract a list of files from the given URL. Simply query the API.
#
# Args: $url     - URL we would normally fetch from.
#       \%port   - Port hash fetched from database.
#       \@files  - Array to put files into.
#
# Retn: $success - False if file list could not be constructed; else, true.
#------------------------------------------------------------------------------

sub GetFiles
{
	my $self = shift;

	my ($url, $port, $files) = @_;

	# Use the project in the source URL when available.  For hashed
	# download directories and older sites, strip the exact version.
	my ($package) = $url =~ m{/packages/source/[^/]+/([\w.-]+)/};
	unless (defined $package) {
		my $version = $port->{ver};
		return 0 unless defined $version && defined $port->{distname};
		($package) = $port->{distname} =~ /^([\w.-]+)-\Q$version\E$/;
		return 0 unless defined $package;
	}

	# The Simple API uses normalized project names (PEP 503).
	$package = lc $package;
	$package =~ s/[-_.]+/-/g;
	return 0 unless $package =~ /^[a-z0-9][a-z0-9-]*$/;
	my $query = "https://pypi.org/simple/$package/";
	my $ua = LWP::UserAgent->new(agent => USER_AGENT,
	                             timeout => $settings{http_timeout});
	_debug("GET $query");
	my $resp = $ua->get($query, Accept => 'application/vnd.pypi.simple.v1+json');
	unless ($resp->is_success) {
		_debug("GET failed: " . $resp->code);
		return 0;
	}

	my $index = eval { decode_json($resp->content) };
	return 0 unless ref $index eq 'HASH' && ref $index->{files} eq 'ARRAY';
	foreach my $file (@{$index->{files}}) {
		next unless ref $file eq 'HASH';
		# A yanked file may carry a reason string, even an empty one.
		my $yanked = $file->{yanked};
		next if defined $yanked && (!ref $yanked || $yanked);
		my $name = $file->{filename} || next;
		next unless $name =~ m{^[^/?#]+\.(?:tar\.(?:gz|bz2|xz)|zip)$};
		my $download = $file->{url} || next;
		next unless $download =~ m{^https://files\.pythonhosted\.org/packages/[^?#]*/\Q$name\E$};
		push @$files, $download;
	}

	return 1;
}


#------------------------------------------------------------------------------
# Func: _debug()
# Desc: Print a debug message.
#
# Args: $msg - Message.
#
# Retn: n/a
#------------------------------------------------------------------------------

sub _debug
{
	my ($msg) = @_;

	$msg = '' if (!$msg);

	print STDERR "(" . __PACKAGE__ . ") $msg\n" if ($settings{debug});
}

1;
