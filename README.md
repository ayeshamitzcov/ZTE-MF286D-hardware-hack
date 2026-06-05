# ZTE MF286D hardware hack — found 2 RCEs

![Target](https://img.shields.io/badge/Target-ZTE%20MF286D-blue)
![Firmware](https://img.shields.io/badge/Firmware-CR__H3GGBMF286DV1.0.0B08-lightgrey)
![Vulnerability](https://img.shields.io/badge/Vulnerability-OS%20Command%20Injection%20(RCE)-red)
![Privilege](https://img.shields.io/badge/Privilege-root-critical)

## What happened
I got a ZTE MF286D and once I opened the case it was clear the whole thing was built to fail security. There were exposed UART pins and firmware scripts that trusted web input without any real validation, which created a straight path from web UI data to root shell execution.

## How I got access
I cracked the case open and found an unused debug header, then used a multimeter to trace the exact ground, TX, and RX pads. After hooking up a CP2104 UART adapter, the serial console started outputting boot text the moment the router powered on, so I could see the loader and interrupt it without the device ever knowing.

That got me into UBoot and from there I changed the boot command line to add `init=/bin/sh`. That option made the kernel boot directly into a shell instead of starting the normal init process and login stack, which is exactly why the router gave me root access with no password.

## Why the setup was annoying
The routers root filesystem is SquashFS, which means its mounted read-only and you cant just write files anywhere. That forced me to do everything from `/tmp` a RAM-backed filesystem that disappears on reboot, so every payload and test script had to be recreated and loaded manually during the session.

It made the process more annoying because I was constantly copying stuff in, testing it, and cleaning up the leftovers after each run.

## What I found in the firmware
I started by checking `/sbin/` for scripts that were called from the web interface, and the ones I found were doing something really stupid they concatenated values from the UI directly into shell commands.

### Bug 1: `/sbin/ping_diag_info.sh`
The ping diagnostics script takes the IP or domain string from the web UI and inserts it into a `busybox ping` command without quoting it.

```bash
busybox ping -4 $ping_ip_domain  ${para1} ${para2} ${para3} ${para4} > $ping_result_patch
```

Because the value is unquoted, any shell metacharacters like `;` or `&&` are not treated as part of the address. Instead the shell parses them as separators and executes whatever comes after them as a separate command.

### Bug 2: `/sbin/ddns.sh`
The DDNS startup script is similar, but it passes the user fields straight into `inadyn`.

```bash
inadyn -u $u -p $pw -a $ddns --dyndns_system dyndns@$srv &
```

In this case the username, password and hostname are all user-controlled values and the script never quotes or sanitizes them. That means an attacker can inject shell syntax into any of those fields and get the router to run it.

## Why this is bad
These bugs are not rare edge cases they are textbook command injection vulnerabilities that happen whenever the router takes web input and passes it to the shell without any protection.

If the web UI allows authenticated users to set a destination address or DDNS credentials, those fields become attack surfaces. In the worst case you dont even need the exact login details if the interface is vulnerable to CSRF and will save the values automatically.

# How can this be used?

On the web GUI you can trigger the ping issue from Advanced > Diagnostics, and the DDNS issue from Advanced > DDNS.

For example, if the ping diagnostics field contains this payload:

```
8.8.8.8; id > /tmp/poc_result.txt
```

the shell command becomes:

```bash
busybox ping -4 8.8.8.8; id > /tmp/poc_result.txt
```

That means the router runs the ping command, then immediately executes `id` as root and writes the result into `/tmp/poc_result.txt`. The whole thing works because the script never stopped the injected text from being interpreted by the shell.

## How to fix it
The vendor needs to stop treating user input as if it is already safe, and the simplest fix is to quote everything before passing it to the shell.

In `/sbin/ping_diag_info.sh` the command should be:

```bash
busybox ping -4 "$ping_ip_domain" "${para1}" "${para2}"
```

Quoting the variables like that makes the shell treat the entire string as a single argument, even if it contains spaces or shell characters. That is the right fix for these bugs, and it would stop the router from interpreting user controlled values as extra commands.
