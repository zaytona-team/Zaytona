"""Gunicorn config — loaded automatically when gunicorn starts in this folder.

Render runs gunicorn with --preload by default, which imports run.py in the
master process before the eventlet worker has patched anything. Patching from
inside that import makes eventlet log "1 RLock(s) were not greened" (the lock
is Python's own import lock for run.py). Patching here, before run.py is
imported, avoids it. run.py keeps its own call for `python run.py`.
"""
import eventlet

eventlet.monkey_patch()
