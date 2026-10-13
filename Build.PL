#!/usr/bin/perl
use strict;
use warnings;
use Module::Build;

# bin/ss has no POD. man/ss.1 is mandoc, so copy it into blib/bindoc
# and let the normal bindoc install path place it in man1.

my $class = Module::Build->subclass(
    class => 'Module::Build::ss',
    code  => <<'SUBCLASS',
sub ACTION_code {
    my $self = shift;
    $self->SUPER::ACTION_code(@_);
    require File::Path;
    require File::Spec;
    my $mandir = File::Spec->catdir($self->blib, 'bindoc');
    File::Path::make_path($mandir);
    $self->copy_if_modified(
        from => File::Spec->catfile('man', 'ss.1'),
        to   => File::Spec->catfile($mandir, 'ss.1'),
    );
}
SUBCLASS
);

my $build = $class->new(
    module_name        => 'ss',
    dist_name          => 'ss',
    dist_version       => '0.3',
    dist_abstract      => 'capture, crop, and save an X11 screenshot',
    dist_author        => 'Todd T. Fries <todd@fries.net>',
    license            => 'open_source',
    script_files       => ['bin/ss'],
    requires           => {
        'perl'     => '5.014',
        'Tk'               => 0,
        'Tk::JPEG'         => 0,
        'Graphics::Magick' => 0,
    },
    configure_requires => {
        'Module::Build' => '0.42',
    },
    add_to_cleanup     => ['ss-*'],
);

$build->create_build_script;
