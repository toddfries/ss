use strict;
use warnings;
use File::Temp qw(tempdir);
use Test::More;

{
    local $ENV{SS_LIBRARY} = 1;
    do './bin/ss';
    die $@ if $@;
}
$ENV{SS_LIBRARY} = 1;

set_image_size(200, 100);

# Each pair is anchor, then pointer. The box is the same pixels.
my @dirs = (
    [10, 10, 80, 60, 'down and right'],
    [80, 10, 10, 60, 'down and left'],
    [10, 60, 80, 10, 'up and right'],
    [80, 60, 10, 10, 'up and left'],
);
for my $d (@dirs) {
    my ($ax, $ay, $x, $y, $name) = @$d;
    my @r = draw_span($ax, $ay, $x, $y);
    is_deeply(\@r, [10, 10, 80, 60], "draw $name");

    # A second motion used to sort the box and then overwrite the
    # lower-right slot, which dropped the press point.
    my $x2 = $x + ($ax <=> $x) * 5;
    my $y2 = $y + ($ay <=> $y) * 5;
    @r = draw_span($ax, $ay, $x2, $y2);
    my ($x1, $y1, $xr, $yr) = @r;
    ok(($x1 == $ax || $xr == $ax) && ($y1 == $ay || $yr == $ay),
        "second motion keeps the $name anchor");
}

is_deeply([draw_span(5, 5, -10, 150)], [0, 5, 5, 99], 'pointer clips, anchor stays');
is_deeply([draw_span(190, 90, 500, 500)], [190, 90, 199, 99], 'pointer clips at the far edges');

is_deeply([resize_span('w', 20, 20, 100, 80, 5, 40)], [5, 20, 100, 80], 'west handle');
is_deeply([resize_span('n', 20, 20, 100, 80, 40, 5)], [20, 5, 100, 80], 'north handle');
is_deeply([resize_span('se', 20, 20, 100, 80, 10, 10)], [10, 10, 20, 20],
    'handle may cross the opposite corner');
is_deeply([resize_span('se', 20, 20, 100, 80, 8, 8)], [8, 8, 20, 20],
    'a later motion still uses the press corners');

ok(!measuring(), 'measure starts disarmed');
set_rect(1, 2, 30, 40);
ok(!defined measure_take(), 'p without m prints nothing');
is(join(' ', rect_list()), '1 2 30 40', 'an unarmed box stays');

measure_arm();
ok(measuring(), 'm arms a measurement');
is(join(' ', rect_list()), '', 'm clears the box');
set_rect(10.2, 20.8, 40.9, 50.1);
is(measure_take(), '10 20 40 50', 'p prints upper left then lower right');
ok(!measuring(), 'p disarms');
is(join(' ', rect_list()), '', 'p clears the box');

measure_arm();
set_rect(5, 5, 5.4, 20);
ok(!defined measure_take(), 'a box with no width is not printed');
ok(measuring(), 'a rejected box stays armed');
is(join(' ', rect_list()), '5 5 5.4 20', 'a rejected box stays on screen');

my $q = atan2(1, 0);    # quarter turn, clockwise in this geometry

ok(abs(rotation_of(0, 0, 100, 100, 50, 10)) < 1e-9, 'handle above the center is zero');
ok(abs(rotation_of(0, 0, 100, 100, 90, 50) - $q) < 1e-9, 'handle to the right is a quarter turn');

my ($tx, $ty) = rot_pt(0, -50, 50, 50, $q);
ok(abs($tx - 100) < 1e-6 && abs($ty - 50) < 1e-6, 'top edge swings to the right');

is(box_hit(10, 10, 10, 10, 80, 60, 0, 8), 'nw', 'corner handle');
is(box_hit(40, 40, 10, 10, 80, 60, 0, 8), 'move', 'inside the box');
is(box_hit(0, 0, 10, 10, 80, 60, 0, 8), '', 'outside the box');
my ($rx, $ry) = rot_handle_pt(10, 10, 80, 60, 0);
is(box_hit($rx, $ry, 10, 10, 80, 60, 0, 8), 'rot', 'dot above the top edge');
is(box_hit(45, 10, 10, 10, 80, 60, 0, 8), 'n', 'top midpoint stays a resize handle');

($rx, $ry) = rot_handle_pt(10, 10, 80, 60, $q);
is(box_hit($rx, $ry, 10, 10, 80, 60, $q, 8), 'rot', 'dot follows the rotation');

is_deeply(
    [resize_turned('e', 10, 10, 110, 60, $q, 60, 95)],
    [10, 10, 120, 60],
    'east handle follows the turned box',
);

my @plain = crop_command(10, 20, 40, 50, 0);
is_deeply(\@plain, ['-crop', '30x30+10+20', '+repage'], 'upright crop is a plain crop');
my @turned = crop_command(0, 0, 80, 40, $q);
like(join(' ', @turned), qr/ 1 -90\.000000 /, 'clockwise box asks for a counterclockwise unrotate');
is(black_draw(10, 20, 40, 50, 0), 'rectangle 10,20 39,49', 'upright blackout is a rectangle');
like(black_draw(0, 0, 80, 40, $q), qr/^polygon /, 'turned blackout is a polygon');

measure_arm();
set_rect(0, 0, 80, 40);
set_angle($q);
is(measure_take(), '0 0 80 40 90.00', 'p adds clockwise degrees');
ok(!box_angle(), 'p clears the angle');

my $dir = tempdir('ssrotXXXX', DIR => '/tmp', CLEANUP => 1);
my $src = "$dir/half.jpg";
my $out = "$dir/up.jpg";
system('convert', '-size', '80x40', 'xc:white',
    '-fill', 'red', '-draw', 'rectangle 0,0 39,39',
    '-fill', 'blue', '-draw', 'rectangle 40,0 79,39',
    $src) == 0 or die "convert src failed\n";
my @op = crop_command(0, 0, 80, 40, $q);
system('convert', $src, @op, '-quality', '100', $out) == 0 or die "convert crop failed\n";
my $blue = `convert \Q$out\E -format '%[fx:int(255*p{40,2}.b)]' info:`;
chomp $blue;
cmp_ok($blue, '>', 200, 'clockwise crop puts the old right edge on top');

done_testing;
