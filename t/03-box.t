use strict;
use warnings;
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

done_testing;
