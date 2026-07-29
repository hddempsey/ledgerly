# New SQLite, WAL, log, and token files should be owner-readable only. `umask`
# subtracts group/other permissions from files created after Rails boots.
File.umask(0o077)
