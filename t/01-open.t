use strict;
use warnings;
use File::Temp qw(tempdir tempfile);
use Graphics::Magick;
use Test::More;

my $dir = tempdir('ssopenXXXX', DIR => '/tmp', CLEANUP => 1);

sub convert_to {
    my ($path, $prefix) = @_;
    my $rc = system('convert', '-size', '8x6', 'xc:red', "$prefix$path");
    die "convert $prefix$path failed\n" if $rc != 0;
    return $path;
}

my $txt = "$dir/note.txt";
open my $tfh, '>', $txt or die $!;
print $tfh "hello\n";
close $tfh;

my $err = `$^X bin/ss \Q$txt\E 2>&1`;
like($err, qr/^ss: not an image: \Q$txt\E\nfile: /s, 'text is not an image');
like($err, qr/^mime: text\/plain/m, 'text mime');
unlike($err, qr/ at bin\/ss line /, 'no perl location on the paste');
is($? >> 8, 1, 'text exits 1');

my $usage = `$^X bin/ss \Q$txt\E \Q$txt\E 2>&1`;
like($usage, qr/^ss: not an image: \Q$txt\E\n/, 'first of two bad files');
is($? >> 8, 1, 'multi bad exits 1');

my $missing = `$^X bin/ss \Q$dir/no-such\E 2>&1`;
like($missing, qr/^ss: \Q$dir\/no-such\E: not a file\n\z/, 'missing file');

my $empty = "$dir/empty";
open my $efh, '>', $empty or die $!;
close $efh;
my $empty_err = `$^X bin/ss \Q$empty\E 2>&1`;
like($empty_err, qr/^ss: not an image: /, 'empty is not an image');

{
    local $ENV{SS_LIBRARY} = 1;
    do './bin/ss';
    die $@ if $@;
}
$ENV{SS_LIBRARY} = 1;
ok(defined &load_image, 'load_image is callable under SS_LIBRARY');

sub shown {
    my ($src) = @_;
    my ($fh, $dest) = tempfile('ssoutXXXX', SUFFIX => '.jpg', DIR => $dir, UNLINK => 0);
    close $fh;
    my $err = eval { load_image($src, $dest); '' };
    $err = $@ if $@;
    return ($err, $dest);
}

sub dims {
    my ($path) = @_;
    my $img = Graphics::Magick->new;
    my $e = $img->Read($path);
    die "read $path: $e\n" if $e;
    return ($img->Get('width'), $img->Get('height'));
}

my @cases = (
    [ "$dir/a.jpg",  'jpeg:' ],
    [ "$dir/a.png",  'png:' ],
    [ "$dir/a.gif",  'gif:' ],
    [ "$dir/a.bmp",  'bmp:' ],
    [ "$dir/a.tif",  'tiff:' ],
    [ "$dir/a.ppm",  'ppm:' ],
    [ "$dir/a.pgm",  'pgm:' ],
    [ "$dir/a.xpm",  'xpm:' ],
    [ "$dir/a.tga",  'tga:' ],
    [ "$dir/a.webp", 'webp:' ],
    [ "$dir/a.ico",  'ico:' ],
    [ "$dir/a.xbm",  'xbm:' ],
    [ "$dir/a.pcx",  'pcx:' ],
    [ "$dir/a.jp2",  'jp2:' ],
);
for my $case (@cases) {
    my ($path, $prefix) = @$case;
    convert_to($path, $prefix);
    my ($load_err, $jpg) = shown($path);
    is($load_err, '', "load $prefix") or next;
    my ($w, $h) = dims($jpg);
    is($w, 8, "$prefix width");
    is($h, 6, "$prefix height");
    unlink $jpg;
}

my $svg = "$dir/a.svg";
open my $sfh, '>', $svg or die $!;
print $sfh '<svg xmlns="http://www.w3.org/2000/svg" width="8" height="6">'
    . '<rect width="8" height="6" fill="red"/></svg>';
close $sfh;
my ($svg_err, $svg_jpg) = shown($svg);
is($svg_err, '', 'load svg') or diag $svg_err;
if ($svg_err eq '') {
    my ($w, $h) = dims($svg_jpg);
    is($w, 8, 'svg width');
    is($h, 6, 'svg height');
}

my $dat = "$dir/picture.dat";
system('cp', "$dir/a.png", $dat) == 0 or die "cp failed\n";
my ($dat_err, $dat_jpg) = shown($dat);
is($dat_err, '', 'png bytes with a .dat name') or diag $dat_err;
if ($dat_err eq '') {
    my ($w, $h) = dims($dat_jpg);
    is("$w x $h", '8 x 6', 'renamed png size');
}

my $bad = "$dir/bad.png";
open my $bfh, '>:raw', $bad or die $!;
print $bfh "\x89PNG\r\n\x1a\nshort";
close $bfh;
my ($bad_err) = shown($bad);
like($bad_err, qr/^ss: unsupported image: \Q$bad\E\n/s, 'bad png is unsupported');
like($bad_err, qr/^mime: image\/png/m, 'bad png mime');
like($bad_err, qr/^head: 89 50 4e 47 /m, 'bad png header');
like($bad_err, qr/^error: /m, 'bad png decoder error');

my $heic = "$dir/a.heic";
open my $hfh, '>:raw', $heic or die $!;
print $hfh pack('H*', '000000186674797068656963000000006d69663168656963');
close $hfh;
my ($heic_err) = shown($heic);
like($heic_err, qr/^ss: unsupported image: /s, 'heic is an image we cannot decode');
like($heic_err, qr/^error: /m, 'heic includes the decoder error');
unlike($heic_err, qr/not an image/, 'heic is not dismissed as a non-image');

done_testing;
