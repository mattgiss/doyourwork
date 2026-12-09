# DOYOURWORK

- Every change people can see adds a few plain-language lines under "Next build" in
  `TESTING-NOTES.md`, in the same pull request: what's new, where to find it, what to try.
  Those notes go to testers in TestFlight's "What to Test", the Play Console's release notes and
  the GitHub release (`android/release.sh` reads them). Rules are at the top of that file.
- Upload with the scripts that fill those notes in: `ios/testflight-upload.sh` for TestFlight,
  `android/play-bundle.sh` then `android/play-upload.py` for Play, `android/release.sh` for
  GitHub releases.
