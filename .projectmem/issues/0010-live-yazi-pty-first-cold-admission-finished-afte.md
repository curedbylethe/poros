# #0010 Live Yazi PTY first cold admission finished after the 3s shelf assertion (running 1).

- 2026-12-13T14:05:23Z `issue`: Live Yazi PTY first cold admission finished after the 3s shelf assertion (running 1).
- 2026-12-13T14:06:04Z `attempt`: Bounded query wait passes hover. Changing permissions during selection causes watcher changes. Recorder startup also exceeds 650ms. (partial)
- 2026-12-13T14:07:01Z `attempt`: Recorder passes with longer timing. Yazi omitted a chmod-modified file even when selection followed chmod. Use immutable PTY fixtures per run. (partial)
- 2026-12-13T14:08:30Z `attempt`: Separate Yazi PTY runs with static fixtures and bounded startup wait pass live, denied and limit tests. (worked)
- 2026-12-13T14:08:38Z `fix`: Yazi 26.9.1 passed three installed CLI modes with isolated immutable file sets. Clipboard change count stayed 524.
