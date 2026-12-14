# Examples

Shell examples run inside the chroot, after opening **Linux Chroot** in the Kindle library. Build commands run on your PC, before copying the image to the Kindle.

## First boot

```bash
apt-get update
apt-get install -y neofetch curl wget git nano htop
neofetch
```

## SSH remote access

```bash
# Inside the chroot:
/ssh

# From your PC:
ssh root@192.168.1.42 -p 2222
```

The password is the one passed to the builder with `--password`, `kindle` by default.

## Python

```bash
apt-get install -y python3 python3-pip
python3 -c "print('Hello from Kindle!')"
pip3 install requests
python3 -c "import requests; print(requests.get('https://ifconfig.me').text)"
```

## Local web server

```bash
apt-get install -y python3
mkdir -p /srv/www
echo "<h1>Served from Kindle</h1>" > /srv/www/index.html
cd /srv/www
python3 -m http.server 8080 &
```

Open `http://<kindle-ip>:8080` from another device on the same network.

## Compile C code

```bash
apt-get install -y gcc make
cat > hello.c <<'EOF'
#include <stdio.h>
#include <sys/utsname.h>

int main(void) {
    struct utsname buffer;
    uname(&buffer);
    printf("Hello from %s %s (%s)\n", buffer.sysname, buffer.release, buffer.machine);
    return 0;
}
EOF
gcc -o hello hello.c
./hello
```

## Network tools

```bash
apt-get install -y nmap netcat-openbsd dnsutils whois tcpdump
nmap -sn 192.168.1.0/24
nmap -sV 192.168.1.1
dig example.com
nc -lvp 4444
```

## Git server

```bash
apt-get install -y git
mkdir -p /srv/git/project.git
cd /srv/git/project.git
git init --bare

# From your PC, with SSH running on the Kindle:
git remote add kindle root@<kindle-ip>:/srv/git/project.git
git push kindle main
```

## Minecraft server (PocketMine-MP)

PocketMine-MP is end-of-life upstream and needs PHP 8.1 or newer with `phar`, `mbstring`, `xml`, `curl` and `openssl`. Install PHP first, then the server:

```bash
# Debian
apt-get install -y php-cli php-mbstring php-xml php-curl php-zip

# Alpine
apk add php83 php83-phar php83-mbstring php83-xml php83-curl php83-openssl

wget https://github.com/pmmp/PocketMine-MP/releases/latest/download/PocketMine-MP.phar
php PocketMine-MP.phar
```

512 MB of RAM is the practical minimum and the server is slow on a Kindle; expect one or two players on LAN.

## Telegram bot

```bash
apt-get install -y python3 python3-pip
pip3 install python-telegram-bot
cat > bot.py <<'EOF'
from telegram import Update
from telegram.ext import ApplicationBuilder, CommandHandler, ContextTypes


async def hello(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    uptime = open("/proc/uptime").read().split()[0]
    await update.message.reply_text(f"Hello from Kindle, uptime {uptime}s")


app = ApplicationBuilder().token("YOUR_BOT_TOKEN").build()
app.add_handler(CommandHandler("hello", hello))
app.run_polling()
EOF
python3 bot.py
```

## IRC bouncer

```bash
apt-get install -y znc
znc --makeconf
```

## Torrents

```bash
apt-get install -y transmission-cli
transmission-cli "magnet:?xt=urn:btih:..." -w /mnt/us/downloads/
```

## Alpine instead of Debian

```bash
sudo bash scripts/build_rootfs.sh --distro alpine --size 256
```

Copy `alpine.ext3` to `/mnt/us/`. The Alpine base system is about 7 MB on disk and the minirootfs tarball is about 3.3 MB. If `debian.ext3` is also present, the terminal asks which image to start. Package manager: `apk add <package>`.

## Arch Linux ARM

```bash
sudo bash scripts/build_rootfs.sh --distro arch --size 2048
```

Arch needs a bigger image. Package manager: `pacman -Syu <package>`.

## Custom distro

```bash
sudo bash scripts/build_rootfs.sh --distro custom \
    --rootfs-url https://example.com/rootfs-armhf.tar.gz \
    --sha256 <digest> \
    --size 1024
```

The image is named `custom.ext3`. Rename it to anything ending in `.ext3` before copying it to the Kindle.
