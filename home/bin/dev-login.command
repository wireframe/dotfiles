#!/usr/bin/env bash
# Starts the project runner at login. Add this file under System Settings, General,
# Login Items; Terminal opens briefly to run it.
#
# A login item instead of a launchd agent, because loading launchd jobs has made
# this laptop's endpoint security kill unrelated processes.
exec "$HOME/bin/dev" up
