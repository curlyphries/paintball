# Playing with friends on your own server

A server is two small things: a web server that hands out the game, and the relay, which passes messages between the players. Neither does any heavy work. Your friends open a web address and play. There is nothing for them to install.

You need:

- A computer that is on whenever you want to play.
- A web address with **https**. Browsers only start the game over https, or from the computer you are sitting at. No web address? [At home without https](#at-home-without-https) works too.

## With Docker

```bash
git clone https://github.com/curlyphries/paintball.git
cd paintball
./deploy.sh
```

That exports the game for the browser and starts the web server and the relay in Docker. It needs Docker with Compose, and [Godot 4.6](https://godotengine.org/download/archive/4.6.2-stable/) with its web export templates (in the Godot editor: Editor, Manage Export Templates, Download and Install). If `godot` isn't on your PATH, say where it is: `GODOT=/path/to/godot ./deploy.sh`.

**Without Godot:** download `paintball-arena-web.zip` from the [releases](https://github.com/curlyphries/paintball/releases), unpack it into `export/web`, and start the server with that:

```bash
unzip paintball-arena-web.zip -d export/web
./deploy.sh --no-export
```

Open <http://localhost:8080> on the same computer to see that it works. To stop it: `docker compose down`.

### The https address

The game waits on port 8080 of that computer and only listens to the computer itself. Put a web server with https in front. The shortest way is [Caddy](https://caddyserver.com/), which gets the certificate by itself. This is its whole settings file:

```
paintball.example.com {
	reverse_proxy 127.0.0.1:8080
}
```

Any other web server will do if it does these three things:

- Pass everything on to `127.0.0.1:8080`.
- Let WebSocket connections through on `/ws`.
- Send each visitor's own address along as `X-Forwarded-For`. The relay takes 10 connections from one address. If nobody can join once ten people are on, this is what's missing.

### Settings

You don't need any. To change one, copy `.env.example` to `.env`, take away the `#` in front of its line, change the value, and run `./deploy.sh` again.

| Setting | Usual value | What it is |
|---|---|---|
| `WEB_PORT` | 8080 | The port the game is served on |
| `WEB_BIND` | 127.0.0.1 | Which address that port listens on. `0.0.0.0` if your https server is another machine. Then add that machine's address to `nginx.conf` as well (`set_real_ip_from`) |
| `RELAY_PORT` | 9090 | The relay's own port. Browsers don't use it, they go through `/ws` |
| `RELAY_BIND` | 127.0.0.1 | Which address that port listens on |
| `MAX_ROOMS` | 50 | Rooms open at the same time |
| `MAX_CONNECTIONS` | 1000 | Players connected at the same time |
| `TRUSTED_PROXIES` | 172.16.0.0/12 | Whose word the relay takes for a visitor's address. Leave it alone unless Docker gave its containers other addresses |

Does Docker say that a port is already allocated? Then something else on that computer uses it. Give `WEB_PORT` or `RELAY_PORT` another number.

`node server/bench.js` shows what a number of full rooms costs your computer. It needs Node, and `npm ci` once in `server/`.

### Updating

```bash
git pull
./deploy.sh
```

Without Godot, unpack the new web zip over the old one and run `./deploy.sh --no-export`. Anybody playing at that moment is disconnected. Players get the new version when they reload the page.

### One container

If your host runs a single container, use the `Dockerfile` in the main folder. It has the web server and the relay in one image. Get the game into `export/web` first, then:

```bash
docker build -t paintball .
docker run -d --restart unless-stopped -p 127.0.0.1:8080:80 paintball
```

## Without Docker

You need a clone of this repository, [Node](https://nodejs.org/) 18 or newer, and a web server.

1. **The game.** Unpack `paintball-arena-web.zip` from a release into `export/web`, or export it yourself:

   ```bash
   mkdir -p export/web
   godot --headless --import
   godot --headless --export-release "Web" export/web/index.html
   ```

2. **The relay.** It listens on port 9090, to this computer only:

   ```bash
   cd server
   npm ci --omit=dev
   npm start
   ```

   Have your system start it again after a reboot, with a systemd service for instance. `PORT`, `HOST`, `MAX_ROOMS`, `MAX_CONNECTIONS` and `TRUSTED_PROXIES` are read from the environment.

3. **The web server** hands out the folder with the game, and passes `/ws` on to the relay. With Caddy:

   ```
   paintball.example.com {
   	encode zstd gzip
   	handle /ws {
   		reverse_proxy 127.0.0.1:9090 {
   			header_up X-Real-IP {remote_host}
   		}
   	}
   	handle {
   		root * /srv/paintball/export/web
   		header Cache-Control no-cache
   		file_server
   	}
   }
   ```

   The `X-Real-IP` line tells the relay each visitor's own address. It takes 10 connections from one address, so without that line only ten people get in. The `Cache-Control` line makes browsers ask for the new version after an update.

The game looks for the relay at its own address with `/ws` on the end. If the page is `https://example.com/paintball/`, that is `https://example.com/paintball/ws`.

To update, get the new files, run `npm ci --omit=dev` again and restart the relay.

## At home without https

Browsers won't start the game from an address like `http://192.168.1.20`. The desktop game for Linux and Windows from the [releases](https://github.com/curlyphries/paintball/releases) doesn't mind. So everybody downloads that, and one computer runs the relay:

1. Start the relay from a clone of this repository, so that your home network can reach it, and let port 9090 through that computer's firewall. It needs [Node](https://nodejs.org/) 18 or newer:

   ```bash
   cd server
   npm ci --omit=dev
   HOST=0.0.0.0 npm start
   ```

   In PowerShell on Windows the last line is `$env:HOST = "0.0.0.0"; npm start`.

   Does it already run in Docker? Then set `RELAY_BIND=0.0.0.0` in `.env` and run `./deploy.sh` again.
2. Everybody makes a text file called `override.cfg` next to the game, with that computer's address in it (`ipconfig` shows it on Windows, `hostname -I` on Linux):

   ```
   [network]

   relay_url="ws://192.168.1.20:9090"
   ```

   In Notepad, choose "All files" when you save it. Otherwise it becomes `override.cfg.txt`, and the game doesn't see it.

Only do this in a network you trust. Without https, nothing that is sent is encrypted.

The same file lets the desktop game join a server with a web address. There it is `relay_url="wss://paintball.example.com/ws"`, and everything is encrypted.

## Playing

Choose **Play Online** and **Create a room**. Send your friends the link, or read them the room code. When everybody is in, the person who made the room starts the match. Up to ten people fit in a room, and the empty places are filled with bots.

Everybody in a room needs the same version of the game. In a browser that is a matter of reloading the page.

## What the relay keeps

Nothing. Rooms only live in its memory, and a room is gone when the last player leaves. Its log says when rooms open and close. Instead of an address it writes a short tag that can't be turned back into one. The web server in front keeps its usual log of visits.
