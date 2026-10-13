use strict;
use warnings;
use Cwd qw(getcwd);
use File::Temp qw(tempdir tempfile);
use POSIX qw(_exit);
use Test::More;

my $dir = tempdir('ssnavXXXX', DIR => '/tmp', CLEANUP => 1);
my $root = getcwd();
my $gui_script;
my $xvfb_pid;
my $display;

END {
    nav_reset() if defined &nav_reset;
    if ($gui_script) {
        unlink $gui_script;
    }
    if ($xvfb_pid) {
        kill 'TERM', $xvfb_pid;
        waitpid($xvfb_pid, 0);
    }
}

sub jpeg_at {
    my ($path) = @_;
    my $rc = system('convert', '-size', '8x6', 'xc:red', "jpeg:$path");
    die "convert $path failed\n" if $rc != 0;
    return $path;
}

my @jpg;
for my $i (0 .. 7) {
    push @jpg, jpeg_at("$dir/n$i.jpg");
}
my $txt = "$dir/note.txt";
open my $tfh, '>', $txt or die $!;
print $tfh "hello\n";
close $tfh;

{
    local $ENV{SS_LIBRARY} = 1;
    do './bin/ss';
    die $@ if $@;
}
$ENV{SS_LIBRARY} = 1;

ok(!defined step_target(0, -1, 5), 'h at the first image stops');
ok(!defined step_target(4,  1, 5), 'l at the last image stops');
is(step_target(0, 1, 5), 1, 'l steps forward');
is(step_target(4, -1, 5), 3, 'h steps back');
ok(!defined step_target(0,  1, 1), 'single image has no next');
ok(!defined step_target(0, -1, 1), 'single image has no previous');
ok(!defined step_target(0, 1, 0), 'empty list has no step');

is_deeply([keep_range(0, 5)], [0, 3], 'start keeps three ahead');
is_deeply([keep_range(4, 5)], [1, 4], 'end keeps three behind');
is_deeply([keep_range(4, 8)], [1, 7], 'middle window is seven images');
is_deeply([keep_range(0, 0)], [0, -1], 'empty keep range');

is_deeply([ahead_targets(0, 5)], [1, 2], 'prefetch is the next two');
is_deeply([ahead_targets(3, 5)], [4], 'prefetch stops at the last image');
is_deeply([ahead_targets(4, 5)], [], 'no prefetch past the end');

my %view_before = map { $_ => 1 } glob('/tmp/ssview*.jpg');

nav_reset(@jpg[0 .. 4]);
is(nav_index(), 0, 'reset starts at the first image');
ok(eval { ensure_slot(0); 1 }, 'load current') or diag $@;
is(next_ahead(), 1, 'first hole is the next image');
ok(eval { ensure_slot(1); 1 }, 'load next') or diag $@;
is(next_ahead(), 2, 'second hole is two ahead');
ok(eval { ensure_slot(2); 1 }, 'load two ahead') or diag $@;
ok(!defined next_ahead(), 'two ahead fills the prefetch');
is(join(',', nav_cached()), '0,1,2', 'three images cached');

ok(eval { ensure_slot(3); 1 }, 'load three ahead') or diag $@;
ok(eval { ensure_slot(4); 1 }, 'load four ahead') or diag $@;
nav_set_index(4);
trim_cache();
is(join(',', nav_cached()), '1,2,3,4', 'three behind the last image stay');
nav_set_index(0);
trim_cache();
is(join(',', nav_cached()), '1,2,3', 'leaving the window drops the last image');
is(nav_index(), 0, 'index stays where it was set');

nav_reset($jpg[0], $txt, $jpg[1]);
ok(eval { ensure_slot(0); 1 }, 'reload first after reset') or diag $@;
my $bad_ok = eval { ensure_slot(1); 1 };
my $bad_err = $@;
ok(!$bad_ok, 'a later file that is not an image dies');
like($bad_err, qr/^ss: not an image: \Q$txt\E\n/, 'later file uses the same report');
is(join(',', nav_cached()), '0', 'a failed load is not cached');

ok(eval { prefetch_one(); 1 }, 'prefetch stores a bad file without throwing') or diag $@;
is(join(',', nav_cached()), '0', 'prefetch does not cache the bad file');
ok(eval { prefetch_one(); 1 }, 'prefetch moves on to the file after a bad one') or diag $@;
is(join(',', nav_cached()), '0,2', 'file after a bad one is cached');

nav_reset(@jpg);
ensure_slot($_) for 0 .. 7;
nav_set_index(4);
trim_cache();
is(join(',', nav_cached()), '1,2,3,4,5,6,7', 'at most seven images stay loaded');

nav_reset();
my @leaked = grep { !$view_before{$_} } glob('/tmp/ssview*.jpg');
is(@leaked, 0, 'dropped images are unlinked') or diag "left @leaked";

sub free_display {
    for my $n (70 .. 89) {
        next if -S "/tmp/.X11-unix/X$n";
        return ":$n";
    }
    die "no free X display\n";
}

$display = free_display();
my $log = "$dir/xvfb.log";
$xvfb_pid = fork();
die "fork Xvfb: $!\n" unless defined $xvfb_pid;
if ($xvfb_pid == 0) {
    open STDOUT, '>', $log or _exit(1);
    open STDERR, '>&', STDOUT;
    exec 'Xvfb', $display, '-screen', '0', '1280x1024x24', '-ac', '-nolisten', 'tcp'
        or _exit(1);
}
my $up = 0;
for (1 .. 50) {
    if (system("xdpyinfo -display $display >/dev/null 2>&1") == 0) {
        $up = 1;
        last;
    }
    select(undef, undef, undef, 0.05);
}
ok($up, "Xvfb $display is up") or do {
    diag "Xvfb log:\n" . do {
        open my $fh, '<', $log or die $!;
        local $/;
        <$fh> // '';
    };
    done_testing();
    exit 1;
};

($gui_script) = do {
    my ($fh, $path) = tempfile('ssnavguiXXXX', SUFFIX => '.pl', DIR => '/tmp', UNLINK => 0);
    print $fh <<'GUI';
use strict;
use warnings;
delete $ENV{SS_LIBRARY};
die "refusing live DISPLAY\n" if ($ENV{DISPLAY} // '') eq ':0' || ($ENV{DISPLAY} // '') eq 'unix:0';
chdir $ENV{SS_NAV_ROOT} or die "chdir: $!\n";
require Tk;
{
    no warnings 'once', 'redefine';
    *Tk::MainLoop = sub {
        my $pump = sub {
            for (1 .. 40) {
                select(undef, undef, undef, 0.02);
                my $n = 0;
                while (Tk::DoOneEvent(Tk::DONT_WAIT())) {
                    last if ++$n > 40;
                }
            }
        };
        # exit inside Tk is an exception. A key callback's DoOneEvent
        # turns _TK_EXIT_(n) into a real exit. This driver calls the
        # commands directly, so catch that here.
        eval {
            $pump->();
            my $cached = join ',', nav_cached();
            die "prefetch cached [$cached], want 0,1,2\n" unless $cached eq '0,1,2';
            do_step(-1);
            die "h left the first image\n" unless nav_index() == 0;
            do_step(1) for 1 .. 4;
            $cached = join ',', nav_cached();
            die "rapid l index ${\nav_index()} cached [$cached]\n"
                unless nav_index() == 4 && $cached eq '1,2,3,4';
            do_step(1);
            die "fifth l index ${\nav_index()}\n" unless nav_index() == 5;
            do_step(1);
            die "l past the end moved to ${\nav_index()}\n" unless nav_index() == 5;
            do_step(-1) for 1 .. 6;
            die "h did not stop at ${\nav_index()}\n" unless nav_index() == 0;
            print "gui-ok\n";
            do_quit();
        };
        if ($@ =~ /^_TK_EXIT_\((\d+)\)/) {
            CORE::exit($1);
        }
        die $@ if $@;
    };
}
do './bin/ss';
die $@ if $@;
die "window returned without quitting\n";
GUI
    close $fh;
    $path;
};

my $out = "$dir/gui.out";
my $pid = fork();
die "fork gui: $!\n" unless defined $pid;
if ($pid == 0) {
    open STDOUT, '>', $out or _exit(1);
    open STDERR, '>&', STDOUT;
    $ENV{DISPLAY} = $display;
    $ENV{SS_NAV_ROOT} = $root;
    delete $ENV{SS_LIBRARY};
    exec $^X, $gui_script, @jpg[0 .. 5]
        or _exit(1);
}
local $SIG{ALRM} = sub { kill 'KILL', $pid };
alarm 20;
waitpid($pid, 0);
my $gui_status = $?;
alarm 0;
my $gui_text = '';
if (open my $fh, '<', $out) {
    local $/;
    $gui_text = <$fh> // '';
}
ok($gui_status == 0 && $gui_text =~ /gui-ok/, 'window prefetches two ahead and h/l stop at the ends')
    or diag "status $gui_status\n$gui_text";

done_testing;
