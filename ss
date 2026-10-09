#!/usr/bin/perl

# Copyright (c) 2026 Todd T. Fries <todd@fries.net>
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

use strict;
use warnings;
use Tk;
use Tk::JPEG;
use File::Path qw(make_path);
use File::Temp qw(tempfile);
use POSIX qw(floor);

my $home = $ENV{HOME} || die "HOME is not set\n";
my $dir  = "$home/upload";
make_path($dir) unless -d $dir;

my ($cfh, $cap) = tempfile('sscapXXXX', SUFFIX => '.jpg', DIR => '/tmp', UNLINK => 0);
close $cfh;

sub capture_interactive {
    my ($dest) = @_;
    unlink $dest;

    # Foreground so the pointer grab works. Often blocked by ImageMagick's X11 policy.
    if (system('import', '-silent', '-quality', '100', $dest) == 0 && -s $dest) {
        return;
    }
    unlink $dest;
    warn "import failed, using xwd\n" if $? != -1;

    my $xwd = "/tmp/ss-$$.xwd";
    unlink $xwd;
    system('xwd', '-silent', '-out', $xwd) == 0 && -s $xwd
        or die "xwd failed\n";

    if (system('convert', $xwd, '-quality', '100', $dest) == 0 && -s $dest) {
        unlink $xwd;
        return;
    }
    unlink $dest;

    # Policy often blocks the XWD coder; netpbm does not care.
    my $rc = system("xwdtopnm \Q$xwd\E | pnmtojpeg --quality=100 > \Q$dest\E");
    unlink $xwd;
    die "could not convert xwd (tried convert and xwdtopnm|pnmtojpeg)\n"
        unless $rc == 0 && -s $dest;
}

capture_interactive($cap);

my @history = ($cap);
my $current = $cap;
my $saved   = 0;   # 1 once the current image reached $dir

my $mw = MainWindow->new(-title => 'ss');
$mw->withdraw;
my $photo = $mw->Photo(-file => $current);
my ($iw, $ih) = ($photo->width, $photo->height);

my $canvas = $mw->Canvas(
    -background       => 'black',
    -scrollregion     => [0, 0, $iw, $ih],
    -xscrollincrement => 1,
    -yscrollincrement => 1,
)->pack(-fill => 'both', -expand => 1);

$canvas->createImage(0, 0, -anchor => 'nw', -image => $photo, -tags => 'shot');

my @rect;
my $mode = '';
my $handle = '';
my ($ax, $ay, $ox1, $oy1, $ox2, $oy2);
my $HANDLE = 8;

sub fit_window {
    my $maxw = $mw->screenwidth  - 48;
    my $maxh = $mw->screenheight - 80;
    my $vw = $iw < $maxw ? $iw : $maxw;
    my $vh = $ih < $maxh ? $ih : $maxh;
    $vw = 1 if $vw < 1;
    $vh = 1 if $vh < 1;
    $canvas->configure(
        -width        => $vw,
        -height       => $vh,
        -scrollregion => [0, 0, $iw, $ih],
    );
    $mw->geometry("${vw}x${vh}");
    $mw->update;
}

sub draw_rect {
    $canvas->delete('croprect');
    $canvas->delete('handle');
    return unless @rect == 4;
    my ($x1, $y1, $x2, $y2) = @rect;
    $canvas->createRectangle(
        $x1, $y1, $x2, $y2,
        -outline => 'red', -width => 2, -tags => 'croprect',
    );
    for my $p ([$x1, $y1], [$x2, $y1], [$x1, $y2], [$x2, $y2],
               [($x1+$x2)/2, $y1], [($x1+$x2)/2, $y2],
               [$x1, ($y1+$y2)/2], [$x2, ($y1+$y2)/2]) {
        $canvas->createRectangle(
            $p->[0]-3, $p->[1]-3, $p->[0]+3, $p->[1]+3,
            -outline => 'red', -fill => 'yellow', -tags => 'handle',
        );
    }
    $canvas->raise('croprect');
    $canvas->raise('handle');
}

sub hit_handle {
    my ($x, $y) = @_;
    return '' unless @rect == 4;
    my ($x1, $y1, $x2, $y2) = @rect;
    my %h = (
        nw => [$x1, $y1], ne => [$x2, $y1],
        sw => [$x1, $y2], se => [$x2, $y2],
        n  => [($x1+$x2)/2, $y1], s => [($x1+$x2)/2, $y2],
        w  => [$x1, ($y1+$y2)/2], e => [$x2, ($y1+$y2)/2],
    );
    for my $name (qw(nw ne sw se n s w e)) {
        my ($hx, $hy) = @{$h{$name}};
        return $name if abs($x-$hx) <= $HANDLE && abs($y-$hy) <= $HANDLE;
    }
    return 'move' if $x >= $x1 && $x <= $x2 && $y >= $y1 && $y <= $y2;
    return '';
}

sub clamp_rect {
    my ($x1, $y1, $x2, $y2) = @_;
    ($x1, $x2) = ($x2, $x1) if $x1 > $x2;
    ($y1, $y2) = ($y2, $y1) if $y1 > $y2;
    $x1 = 0 if $x1 < 0; $y1 = 0 if $y1 < 0;
    $x2 = $iw-1 if $x2 > $iw-1;
    $y2 = $ih-1 if $y2 > $ih-1;
    return ($x1, $y1, $x2, $y2);
}

sub event_xy {
    return ($canvas->canvasx($Tk::event->x), $canvas->canvasy($Tk::event->y));
}

$canvas->Tk::bind('<ButtonPress-1>' => sub {
    my ($x, $y) = event_xy();
    my $hit = hit_handle($x, $y);
    ($ax, $ay) = ($x, $y);
    if ($hit eq 'move') {
        $mode = 'move';
        ($ox1, $oy1, $ox2, $oy2) = @rect;
    } elsif ($hit) {
        $mode = 'resize';
        $handle = $hit;
    } else {
        $mode = 'draw';
        @rect = ($x, $y, $x, $y);
        draw_rect();
    }
    $canvas->focusForce;
});

$canvas->Tk::bind('<B1-Motion>' => sub {
    return unless $mode;
    my ($x, $y) = event_xy();
    $x = 0 if $x < 0; $y = 0 if $y < 0;
    $x = $iw-1 if $x > $iw-1;
    $y = $ih-1 if $y > $ih-1;
    if ($mode eq 'draw') {
        $rect[2] = $x; $rect[3] = $y;
        @rect = clamp_rect(@rect);
    } elsif ($mode eq 'move') {
        my $dx = $x - $ax;
        my $dy = $y - $ay;
        my $rw = $ox2 - $ox1;
        my $rh = $oy2 - $oy1;
        my $nx = $ox1 + $dx;
        my $ny = $oy1 + $dy;
        $nx = 0 if $nx < 0;
        $ny = 0 if $ny < 0;
        $nx = $iw-1-$rw if $nx+$rw > $iw-1;
        $ny = $ih-1-$rh if $ny+$rh > $ih-1;
        @rect = ($nx, $ny, $nx+$rw, $ny+$rh);
    } elsif ($mode eq 'resize') {
        my ($x1, $y1, $x2, $y2) = @rect;
        $x1 = $x if $handle =~ /w/;
        $x2 = $x if $handle =~ /e/;
        $y1 = $y if $handle =~ /n/;
        $y2 = $y if $handle =~ /s/;
        @rect = clamp_rect($x1, $y1, $x2, $y2);
    }
    draw_rect();
});

$canvas->Tk::bind('<ButtonRelease-1>' => sub { $mode = ''; });

sub reload_image {
    my ($path) = @_;
    $photo->blank;
    # '-shrink' is a bare flag. Without it the photo keeps the old
    # dimensions, so the window stays at the pre-crop size.
    $photo->read($path, '-shrink');
    ($iw, $ih) = ($photo->width, $photo->height);
    $canvas->coords('shot', 0, 0);
    @rect = ();
    draw_rect();
    fit_window();
    $mw->title("ss  ${iw}x${ih}   c=crop  b=black  s=save  n=new  q/Esc=quit");
}

sub do_crop {
    return unless @rect == 4;
    my ($x1, $y1, $x2, $y2) = clamp_rect(@rect);
    my $w = floor($x2 - $x1);
    my $h = floor($y2 - $y1);
    return if $w < 2 || $h < 2;
    my ($fh, $out) = tempfile('sscropXXXX', SUFFIX => '.jpg', DIR => '/tmp', UNLINK => 0);
    close $fh;
    my $geom = sprintf('%dx%d+%d+%d', $w, $h, floor($x1), floor($y1));
    system('convert', $current, '-crop', $geom, '+repage', '-quality', '100', $out) == 0
        or do { unlink $out; return };
    push @history, $out;
    $current = $out;
    reload_image($current);
}

sub next_path {
    my $n = 1;
    $n++ while -e "$dir/ss$n.jpg";
    return "$dir/ss$n.jpg";
}

sub notify {
    my ($msg) = @_;
    # Double-fork, then wait only for the intermediate child.
    # $SIG{CHLD}='IGNORE' reaps system()'s child, so import/convert
    # return ECHILD. A successful import was then followed by xwd.
    my $pid = fork();
    return unless defined $pid;
    if ($pid) {
        waitpid($pid, 0);
        return;
    }
    my $grand = fork();
    POSIX::_exit(1) unless defined $grand;
    POSIX::_exit(0) if $grand;
    exec('xmessage', '-center', '-buttons', 'OK:0', $msg) or POSIX::_exit(1);
}

sub do_save {
    my $dest = next_path();
    system('convert', $current, '-quality', '100', $dest) == 0
        or do { warn "convert failed\n"; return };
    $saved = 1;
    notify("Wrote $dest");
    Tk->break;
}

sub do_black {
    return unless @rect == 4;
    my ($x1, $y1, $x2, $y2) = clamp_rect(@rect);
    return if floor($x2 - $x1) < 1 || floor($y2 - $y1) < 1;
    my ($fh, $out) = tempfile('ssblackXXXX', SUFFIX => '.jpg', DIR => '/tmp', UNLINK => 0);
    close $fh;
    my $draw = sprintf('rectangle %d,%d %d,%d',
        floor($x1), floor($y1), floor($x2) - 1, floor($y2) - 1);
    system('convert', $current, '-fill', 'black', '-draw', $draw, '-quality', '100', $out) == 0
        or do { unlink $out; return };
    push @history, $out;
    $current = $out;
    my $keep = [@rect];   # keep the box so 'b' can stamp another region
    $saved = 0;
    reload_image($current);
    @rect = @$keep;
    draw_rect();
}

sub do_new {
    if (!$saved) {
        my $rc = system('xmessage', '-center', '-title', 'ss',
            '-buttons', 'discard and new:2,save and new:3,abort:4',
            'Current image not saved yet.  What now?') >> 8;
        return if $rc != 2 && $rc != 3;   # abort (or window closed)
        if ($rc == 3) {
            do_save();
            return unless $saved;         # save failed, keep what we have
        }
    }
    for my $p (@history) { unlink $p unless $p eq $cap; }
    # Get the ss window off the screen so the new grab does not include it.
    $mw->withdraw;
    $mw->update;
    select(undef, undef, undef, 0.2);
    capture_interactive($cap);
    @history = ($cap);
    $current = $cap;
    $saved = 0;
    reload_image($current);
    $mw->deiconify;
    $mw->raise;
    $canvas->focusForce;
}

sub do_quit {
    unlink @history;
    exit 0;
}

# One bind site only. Canvas + toplevel both bound was the double save.
$mw->bind('<Key-c>' => \&do_crop);
$mw->bind('<Key-C>' => \&do_crop);
$mw->bind('<Key-s>' => \&do_save);
$mw->bind('<Key-S>' => \&do_save);
$mw->bind('<Key-b>' => \&do_black);
$mw->bind('<Key-B>' => \&do_black);
$mw->bind('<Key-n>' => \&do_new);
$mw->bind('<Key-N>' => \&do_new);
$mw->bind('<Key-q>' => \&do_quit);
$mw->bind('<Key-Q>' => \&do_quit);
$mw->bind('<Escape>' => \&do_quit);

$mw->protocol('WM_DELETE_WINDOW' => \&do_quit);
fit_window();
$mw->title("ss  ${iw}x${ih}   c=crop  b=black  s=save  n=new  q/Esc=quit");
$canvas->focusForce;
$mw->deiconify;
$mw->raise;
MainLoop;
