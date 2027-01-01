# Hatch

Hatch keeps the web apps you use all day (chat, mail, notes, music, an AI
assistant) one click or one shortcut away. A site opens in the notch where you
left it, and goes when you click outside, unless you pin it.

A Droplet for [Droppy](https://getdroppy.app), built with
[DroppyKit](https://getdroppy.app/docs/droppykit).

## What it does

- The shelf widget shows your sites as tiles. Click one to open it. An unread
  count appears on the tile when the site puts one in its page title.
- A tile shows the site's own icon once you have opened the site, and its first
  letter until then.
- In the notch you get the page, your sites down the side, and back and reload
  in the header. The options button has the rest: search, find in page, zoom,
  select all, open in your browser, edit, remove.
- Press Command-L to type an address or search the web, and Command-F to find a
  word in the page.
- The pin in the header keeps a site open while you work in another app. When you
  click elsewhere the notch closes for a moment and the site comes back. Close it
  with its close button, your shortcut or a click on the notch.
- Each site asks for its phone layout or its desktop one, and remembers its zoom.
- Profiles keep logins apart, so one site can hold two accounts.
- A hidden site goes to sleep after 15 minutes and comes back where it was. It
  stays awake while it plays sound or downloads. One you set to stay loaded
  never sleeps, and loads again when Droppy starts.
- It can pause sound and video when you close it. Off, music goes on playing.
- Sign-in windows open inside Hatch, with the address they came from on top.
- Links to other sites that ask for a new window open in your default browser.
- AI apps connected to Droppy's MCP server can list and open your sites. They
  can read the open page only after you allow it.

## How to use it

1. Open the shelf, press the grid button and pick Hatch.
2. Press Add a site and type an address. Open once shows a page without saving it.
3. Set a shortcut in Droppy's Settings, under Shortcuts. None is set at first.

Click in a page to type in it. While a page has the keyboard, Command-1 to
Command-9 pick a site, Control-Tab goes to the next one, Command-R reloads, Command-[ and Command-] go back and
forward, Command with plus, minus or 0 changes the zoom, and Command-W closes
Hatch.

These links work from other apps and scripts:

- `droppy://droplet/hatch/toggle`
- `droppy://droplet/hatch/site?name=Mail`
- `droppy://droplet/hatch/open?url=https://example.com`

## Settings

- Sites: add, edit, reorder and remove them, and export or import the list.
- Opening: the shortcut, the size in the notch, and whether a site stays open
  when you click elsewhere.
- Browsing: when hidden sites sleep, the search engine, site icons, pausing sound
  and video, where new windows open, blocking common trackers, and whether AI apps
  may read the open page.
- Profiles: add one, clear its logins and data, or remove it.

## What it does not do

- Browser extensions do not run in it, and passkeys may not work.
- Droppy keeps Command-A for itself, so it does not select the text in a page.
  Use Select all in the options button.
- Sites cannot use the camera or the microphone, so join calls in
  your browser.
- Some sites refuse to sign you in outside a full browser.
- The tracker list is short. It is no substitute for an ad blocker.
- Sites do not sync between Macs. Export the list and import it on the other one.

## Privacy

Hatch contacts the sites you open and, when you search, the search engine you
chose. It has no server and collects nothing. When you open a site it also fetches
the icon that site names, without cookies, and keeps a small copy on this Mac.
Adding a site tells that site nothing, and you can turn icons off.

Your site list and settings are in Droppy's preferences on this Mac. Cookies and
logins are in WebKit's storage on this Mac, one store for each profile, separate
from Safari. Removing Hatch erases them. The exported file holds names and
addresses, no logins.

`network-client` loads your sites, `expanded-surface` shows them in the notch,
and `global-shortcuts` is for the shortcut you choose. When the notch closes on a
pinned site, Hatch checks whether you had just clicked, and where the pointer is,
to decide if the site should come back.

## License

MIT. See [LICENSE](LICENSE).
