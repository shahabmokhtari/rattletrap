# Decisions

Newest last.

1. **Idea: Percussive Maintenance.** See UNIQUENESS.md. The name is the old joke for hitting a machine until it works.
2. **Nothing is synthesised or bundled.** Every sound comes from the user's Mac. Missing drums are *machined* from
   sounds that exist (pitched, trimmed, filtered), never faked. The claim must stay literally true.
3. **No language model.** The diary prototype showed what bolted-on prose looks like. On-device machine learning is
   used where it earns its place: Apple's SoundAnalysis keeps recorded speech out of kits and says what a sound resembles.
4. **Test harness inside the app** (test configuration only), because this machine grants the shell neither Screen
   Recording nor Accessibility and nobody is there to approve them.
5. **Reading only.** The app never writes to another app or system folder; work orders store paths and measurements, no audio.
