# ss
```
Date: Fri, 09 Oct 2026 13:54:47 -0500
Subject: ss - capture, crop, and save an X11 screenshot
From: Todd T. Fries <todd@fries.net>
To: anyone reading this
```

ss grabs a rectangle of the X11 screen, shows it in a window, and writes a JPEG under ~/upload. Drag a box with the mouse, then c crops, b blacks that rectangle out, s saves, n grabs again, and q quits.

import does the grab. If ImageMagick refuses it, ss falls back to xwd and converts the dump with convert, or with xwdtopnm and pnmtojpeg. The manual in man/ss.1 is the full description.

Runtime needs Perl with Tk and Tk::JPEG, an X11 display, xmessage, and ImageMagick (import and convert). The fallback path also needs xwd, xwdtopnm, and pnmtojpeg.

Install with Module::Build:

```
perl Build.PL
./Build
./Build test
./Build install
```

That copies bin/ss onto the Perl script path and man/ss.1 into the man1 directory. A home prefix works the same way:

```
perl Build.PL --install_base "$HOME/local"
./Build
./Build install
```

Thanks,

```
--
Todd Fries .. todd@fries.net .. twitter:@unix2mars .. github:toddfries

Label   | Data           | Notes
--------+----------------+------------------------------
Motto   | In support of  | free software solutions.
Phone   | 1.405.252.0702 | SMS/voice everywhere
Mobile  | 1.405.203.6124 | SMS/voice mobile only
Employer| self employed  | Free Daemon Consulting, LLC
Address | PO Box 16169   | Oklahoma City, OK 73113-2169
PGP     | 3F42004A       |
```
