use strict;
use warnings;
use Test::More tests => 1;

my $rc = system($^X, '-c', 'bin/ss');
is($rc, 0, 'bin/ss compiles');
