# Card images and offline play

The host uses card images and audio from local storage first. In
online mode, it fetches missing files from the original project's CDN and
keeps successful responses in a room-specific Docker volume. Browse the cards
and open the scenario you plan to play while online to fill that cache.
Other players in the same room share the cache. It persists when you stop
the room and has a 4 GB size target. Nginx may evict entries to stay within
that target, recover free disk space or remove files unused for 180 days.
Game backups cover play data. Keep separately permissioned artwork files and
custom card images in your own backup.

Paths below are relative to `%LOCALAPPDATA%\ArkhamHost` on Windows and
`~/.local/share/arkham-host` on Linux.

To use cached files with CDN access disabled, stop the room and create an
empty file named `config/offline-assets` with no extension. Start the room and check the image
mode in the host panel. Unavailable images return 404 immediately. Removing
the file with the room stopped enables CDN access again, provided there is
no local `img/arkham/cards` directory.

If you have artwork you are permitted to use, place it in
`img/` following the game's original paths. For
example, a card at `/img/arkham/cards/12345.jpg` belongs in
`img/arkham/cards/12345.jpg`. For compatibility with existing installations,
an `img/arkham/cards/` directory also enables offline mode. Keep the same
relative paths for portraits and other images. Files under
`img/custom/` are served only from local storage.

Offline mode covers artwork and audio requests. The game, database and
localized frontend images must already be present in Docker to start without
internet access. Remote invitations and online deck services need a network
connection.
