# ss
```
Date: Fri, 04 Dec 2026 14:57:25 -0600
Subject: ss - capture, crop, and save an X11 screenshot
From: Todd T. Fries <todd@fries.net>
To: anyone reading this
```

ss grabs a rectangle of the X11 screen, shows it in a window, and writes a JPEG under ~/upload. `ss file ...` shows existing images instead. The type comes from the contents, not the filename. `h` and `l` move to the previous and next image and stop at the ends. Drag a box with the mouse, then c crops, b blacks that rectangle out, s saves, n grabs again, and q quits. m clears the box and arms a measurement; p prints its corners and clears it. A round handle on a short line above the box rotates it.

If the first file is not an image, ss says so and exits. If it is an image this build cannot decode, ss prints a short report (file(1) text, MIME type, header bytes, decoder error) and exits. A later file prints the same report, and the window stays on the image it was already showing.

import does the grab. If ImageMagick refuses it, ss falls back to xwd and converts the dump with convert, or with xwdtopnm and pnmtojpeg. The manual in man/ss.1 is the full description.

Runtime needs Perl with Tk and Tk::JPEG, Graphics::Magick for opening files, an X11 display, xmessage, and ImageMagick (import and convert). The fallback path also needs xwd, xwdtopnm, and pnmtojpeg.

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
