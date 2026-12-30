# Decisions

Newest last.

1. **Idea: an instrument made of the sounds inside your apps.** See UNIQUENESS.md.
2. **Nothing is synthesised or bundled.** Every sound comes from the user's Mac. Missing drums are *machined* from
   sounds that exist (pitched, trimmed, filtered), never faked. The claim must stay literally true.
3. **No language model.** The diary prototype showed what bolted-on prose looks like. On-device machine learning is
   used where it earns its place: Apple's SoundAnalysis keeps recorded speech out of kits and says what a sound resembles.
4. **Test harness inside the app** (test configuration only), because this machine grants the shell neither Screen
   Recording nor Accessibility and nobody is there to approve them.
5. **Reading only.** The app never writes to another app or system folder; work orders store paths and measurements, no audio.
6. **The shader ships as source** and compiles at launch. This Mac's Xcode has no Metal toolchain, and fetching one is a
   large download nobody was here to approve. It costs a few milliseconds, and a failure is reported on the nameplate.
7. **Keys follow position, not letters.** The four rows map by key code, and the lettering follows the keyboard layout,
   so the instrument has the same shape on a French or German keyboard.
8. **AppKit owns the windows and menus, SwiftUI draws inside them.** SwiftUI menus did not refresh while the app was
   inactive, which left Undo and the catalogue switched off. Every menu item now works out its own state when used.
9. **Recorded speech is kept out.** "Welcome to VoiceOver" on the snare is funny once. An app with nothing but speech is
   still playable.
10. **Messages take over the nameplate** instead of adding banners. One place speaks.
11. **Hammering Return collapses** into one more set of sounds, not a queue.
12. **The catalogue is a drawer that widens the window**, so the keys never move under the hands. Where there is no room
    (full screen, small displays) the bench shrinks instead.
13. **Dropped the brass collar for kept sounds.** Gold already means "tones". The clamp is black or white.
14. **Found sounds are tried in the wells during the first search.** The wait became the introduction. It is skipped with
    Reduce Motion.
15. **Copies differ.** When one sound sits on several keys, each copy steps up in pitch and carries punch marks: one on the
    second, two on the third. At first the copies were smaller, but size means loudness everywhere else, and a designer read
    them as quieter. Four sounds from Mail still make an instrument, not four sounds repeated ten times.
16. **A disc wherever a sound appears**: bench, catalogue, held sound, help. The round 3 review found that the idea stopped
    at the edge of the bench, and it was right.
17. **The machine explains itself one line at a time**, at the moment it matters, about 120 strikes long in all, then never
    again. There is no tour.
18. **One name and one length is one sound.** Apps ship the same recording in several formats; counting them twice would
    make the headline number a lie.
19. **Listening to all sounds runs on the efficiency cores**, once, for about a minute. Slower, but no fan and no heat.
20. **Universal, macOS 15 and later.** Built for Intel too, though it could only be run natively on Apple silicon here.
21. **File names become titles.** At first the raw names were left as found, because they are funny. As a headline at 34
    points `end_call_tone_cept` looked broken instead. The real name is shown on hover and can still be searched for.
22. **A sound has no colour until it has a key.** Colour means "row" and nothing else.
23. **Muting is the only mixing control.** Two first-time users asked for it, and it is one click on a word that was already
    there. Row volumes would need a slider for each row and would turn an instrument into a mixer.
24. **Placing a sound by hand keeps it.** New Sounds throwing away a deliberate choice was the one time the app felt careless.
25. **Is it remarkable?** The idea is: every reviewer who saw it cold could say it in one sentence, and all said they would
    show it to a friend that week. The first ten seconds are the strongest part. The honest limit is the second week: it holds
    people who like making loops, and is a party trick for the rest. Work orders, one-app kits and new sounds turning up after
    installs are the reasons to come back. Nothing pointed to a better idea, so it was polished rather than redesigned.
26. **Old discs drop down the hole.** They used to be lifted out, which took them over the letters and needed them to fade.
    Going down needs neither: they stay solid, and the way out is the hole they sat in.
27. **New means new.** New Sounds leaves out everything just heard, including the same recording under another name. Pure
    chance gave two familiar keys a press, and that looked like a fault.
28. **Only a request that succeeds may win.** Dropping, opening and choosing overlap when somebody is quick. Each gets a
    number, and the newest one that works out decides.
29. **Nobody reaches the bench unheard.** Every sound the app chooses is listened to first, even if that takes a moment,
    because one voice in a drum kit gives the whole idea away. A sound somebody asks for by name is theirs to choose, voice or not.
30. **Command-Z takes back what has not come yet.** What was asked for last goes first, even while it is still on its way, and
    the menu names it. The change before it stays.
31. **Listen first to what is scarce.** In the first half minute the app listens to a few sounds for every row before the
    rest, so that new sounds are both quick and new.
32. **When polishing stops.** The brief asks for at least five rounds, and for going on until one is clean.
    A finding that needs two requests within a fraction of a second was still fixed when the fix was small.
    Round 23 was clean and is the last. The rounds before it each found one smaller bug, the last four of one family (two parts
    of the screen naming different keys), until the rule moved from the view into the model.
33. **The name is Rattletrap.** It was built under the name Percussive Maintenance, the old joke for hitting a machine until
    it works: funny, but long, hard to say and hard to type. A rattletrap is a machine that rattles, a trap set is a drum kit,
    and no Mac app of that name was found.
34. **The pictures show Apple's sounds only.** They were taken with the search limited to macOS and Apple's own apps, so that they
    look like something anyone can get and say nothing about whose Mac it was.
35. **The website makes its own sounds and says so.** A web page cannot look inside a Mac, and publishing other people's sounds
    is not ours to do. So the page works its sounds out in the browser, cuts their discs with the app's own sums, and tells the
    visitor that the app does the opposite.
