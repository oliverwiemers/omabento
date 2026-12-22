#!/usr/bin/env python3
"""A music player for the tests and pictures, on whatever session bus it is given.

  player.py FILE [CALLS]

FILE is a JSON list of players: {"name", "identity", "status", "position",
"title", "artist", "album", "length", "art"}, times in seconds. What they are
told to do is done and written to CALLS.
"""

import json
import sys
import time

from gi.repository import Gio, GLib

INTERFACE = """<node>
<interface name="org.mpris.MediaPlayer2">
  <method name="Raise"/><method name="Quit"/>
  <property name="CanQuit" type="b" access="read"/><property name="CanRaise" type="b" access="read"/>
  <property name="HasTrackList" type="b" access="read"/><property name="Identity" type="s" access="read"/>
  <property name="SupportedUriSchemes" type="as" access="read"/><property name="SupportedMimeTypes" type="as" access="read"/>
</interface>
<interface name="org.mpris.MediaPlayer2.Player">
  <method name="Next"/><method name="Previous"/><method name="Pause"/><method name="PlayPause"/><method name="Stop"/><method name="Play"/>
  <method name="Seek"><arg name="Offset" type="x" direction="in"/></method>
  <method name="SetPosition"><arg name="TrackId" type="o" direction="in"/><arg name="Position" type="x" direction="in"/></method>
  <signal name="Seeked"><arg name="Position" type="x"/></signal>
  <property name="PlaybackStatus" type="s" access="read"/><property name="Rate" type="d" access="readwrite"/>
  <property name="Metadata" type="a{sv}" access="read"/><property name="Volume" type="d" access="readwrite"/>
  <property name="Position" type="x" access="read"/><property name="MinimumRate" type="d" access="read"/>
  <property name="MaximumRate" type="d" access="read"/><property name="CanGoNext" type="b" access="read"/>
  <property name="CanGoPrevious" type="b" access="read"/><property name="CanPlay" type="b" access="read"/>
  <property name="CanPause" type="b" access="read"/><property name="CanSeek" type="b" access="read"/>
  <property name="CanControl" type="b" access="read"/>
</interface></node>"""
PLAYER = "org.mpris.MediaPlayer2.Player"


class Player:
    def __init__(self, about, calls):
        self.about = about
        self.calls = calls
        self.playing = about.get("status", "Playing") == "Playing"
        self.at = about.get("position", 0) * 1_000_000
        self.since = time.monotonic()
        self.track = 1
        # Each on a connection of its own: they all have the same object path.
        self.bus = Gio.DBusConnection.new_for_address_sync(
            Gio.dbus_address_get_for_bus_sync(Gio.BusType.SESSION),
            Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION)
        for interface in Gio.DBusNodeInfo.new_for_xml(INTERFACE).interfaces:
            self.bus.register_object("/org/mpris/MediaPlayer2", interface, self.call, self.read, None)
        Gio.bus_own_name_on_connection(self.bus, "org.mpris.MediaPlayer2." + about["name"], 0)

    def position(self):
        return int(self.at + ((time.monotonic() - self.since) * 1_000_000 if self.playing else 0))

    def place(self, at):
        self.at, self.since = at, time.monotonic()

    def metadata(self):
        about = self.about
        found = {"mpris:trackid": GLib.Variant("o", f"/track/{self.track}"), "xesam:title": GLib.Variant("s", about.get("title", ""))}
        if about.get("artist"):
            found["xesam:artist"] = GLib.Variant("as", [about["artist"]])
        if about.get("album"):
            found["xesam:album"] = GLib.Variant("s", about["album"])
        if about.get("length"):
            found["mpris:length"] = GLib.Variant("x", about["length"] * 1_000_000)
        if about.get("art"):
            found["mpris:artUrl"] = GLib.Variant("s", about["art"])
        return GLib.Variant("a{sv}", found)

    def read(self, _bus, _sender, _path, _interface, name):
        values = {
            "Identity": ("s", self.about.get("identity", "Player")), "PlaybackStatus": ("s", "Playing" if self.playing else "Paused"),
            "Position": ("x", self.position()), "SupportedUriSchemes": ("as", []), "SupportedMimeTypes": ("as", []),
            "Rate": ("d", 1.0), "MinimumRate": ("d", 1.0), "MaximumRate": ("d", 1.0), "Volume": ("d", 1.0),
            "CanQuit": ("b", False), "CanRaise": ("b", False), "HasTrackList": ("b", False),
        }
        return self.metadata() if name == "Metadata" else GLib.Variant(*values.get(name, ("b", True)))

    def tell(self, names):
        changed = {name: self.read(None, None, None, None, name) for name in names}
        self.bus.emit_signal(None, "/org/mpris/MediaPlayer2", "org.freedesktop.DBus.Properties", "PropertiesChanged",
                             GLib.Variant("(sa{sv}as)", (PLAYER, changed, [])))

    def call(self, _bus, _sender, _path, _interface, method, arguments, invocation):
        given = arguments.unpack()
        if self.calls:
            with open(self.calls, "a", encoding="utf-8") as handle:
                # To the second, or it would never be the same twice.
                said = f" {given[-1] // 1_000_000}" if given else ""
                handle.write(f"player {self.about['name']} {method}{said}\n")
        if method in ("Play", "Pause", "PlayPause", "Stop"):
            self.place(self.position())
            self.playing = method == "Play" or method == "PlayPause" and not self.playing
            self.tell(["PlaybackStatus"])
        elif method in ("Next", "Previous") and self.about.get("next"):
            self.about = {**self.about, **self.about["next"]}
            self.track += 1
            self.place(0)
            self.tell(["Metadata"])
        elif method in ("Seek", "SetPosition"):
            self.place(max(0, self.position() + given[0] if method == "Seek" else given[1]))
            self.bus.emit_signal(None, "/org/mpris/MediaPlayer2", PLAYER, "Seeked", GLib.Variant("(x)", (self.position(),)))
        invocation.return_value(None)


with open(sys.argv[1], encoding="utf-8") as source:
    players = [Player(about, sys.argv[2] if len(sys.argv) > 2 else "") for about in json.load(source)]
GLib.MainLoop().run()
