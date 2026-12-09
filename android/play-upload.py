#!/usr/bin/env python3
"""Upload a Play bundle to a testing track, with the release notes from "Next build" in
TESTING-NOTES.md.

    android/play-upload.py build/DOYOURWORK-play-1.9-31.aab            # a draft on Closed testing - Alpha
    android/play-upload.py <aab> --track internal                     # another track
    android/play-upload.py <aab> --release                            # also send it out (for review)
    android/play-upload.py --dry-run                                  # show the notes, send nothing

By default the release is left as a draft, so someone still presses "Send for review" in the
Play Console. Needs a Google Cloud service account with release access to the app in the Play
Console, its JSON key at ~/.android/doyourwork-play-service-account.json (or
PLAY_SERVICE_ACCOUNT). android/PlayStore/README.md ("Uploading from this Mac") says how.
Uses only the standard library and openssl. The key is never printed: openssl reads it from a
private temporary file that's deleted straight away.
"""
import argparse, base64, json, os, subprocess, sys, tempfile, time, urllib.parse, urllib.request

PACKAGE = "com.doyourwork.app"
API = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PACKAGE}"
UPLOAD = f"https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/{PACKAGE}"
HERE = os.path.dirname(os.path.abspath(__file__))


def next_build_notes(path):
    on, lines = False, []
    for line in open(path, encoding="utf-8").read().split("\n"):
        if line.startswith("## "):
            if on:
                break
            on = line.startswith("## Next build")
            continue
        if on:
            lines.append(line)
    return "\n".join(lines).strip()


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def access_token(account):
    now = int(time.time())
    header = b64url(json.dumps({"alg": "RS256", "typ": "JWT"}).encode())
    claims = b64url(json.dumps({
        "iss": account["client_email"], "scope": "https://www.googleapis.com/auth/androidpublisher",
        "aud": account["token_uri"], "iat": now, "exp": now + 1800}).encode())
    signing = f"{header}.{claims}".encode()
    with tempfile.TemporaryDirectory() as d:
        key = os.path.join(d, "key.pem")
        fd = os.open(key, os.O_WRONLY | os.O_CREAT, 0o600)
        with os.fdopen(fd, "w") as f:
            f.write(account["private_key"])
        signature = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key], input=signing,
                                   capture_output=True, check=True).stdout
    assertion = f"{header}.{claims}.{b64url(signature)}"
    body = urllib.parse.urlencode({"grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
                                   "assertion": assertion}).encode()
    return call("POST", account["token_uri"], body, "application/x-www-form-urlencoded")["access_token"]


def call(method, url, body=None, content_type="application/json", token=None):
    req = urllib.request.Request(url, data=body, method=method)
    if body is not None:
        req.add_header("Content-Type", content_type)
    if token:
        req.add_header("Authorization", f"Bearer {token}")
    try:
        with urllib.request.urlopen(req, timeout=600) as r:
            text = r.read()
    except urllib.error.HTTPError as e:
        sys.exit(f"play-upload: {method} {url.split('?')[0]} answered {e.code}: {e.read()[:600].decode(errors='replace')}")
    return json.loads(text) if text else {}


def main():
    p = argparse.ArgumentParser(description="Upload a Play bundle with release notes from TESTING-NOTES.md.")
    p.add_argument("aab", nargs="?")
    p.add_argument("--track", default="alpha", help="alpha (Closed testing - Alpha, the default), internal, beta or production")
    p.add_argument("--release", action="store_true", help="send it out instead of leaving a draft")
    p.add_argument("--notes", default=os.path.join(HERE, "..", "TESTING-NOTES.md"))
    p.add_argument("--dry-run", action="store_true")
    a = p.parse_args()

    notes = next_build_notes(a.notes)
    if not notes:
        sys.exit(f'play-upload: nothing under "## Next build" in {a.notes}')
    if len(notes) > 500:
        sys.exit(f"play-upload: the notes are {len(notes)} characters; Play takes 500. Shorten \"Next build\".")
    if a.dry_run:
        print(f"Release notes would be ({len(notes)} characters):\n\n{notes}")
        return
    if not a.aab or not os.path.isfile(a.aab):
        sys.exit("play-upload: give the .aab to upload (android/play-bundle.sh prints it)")
    key_path = os.environ.get("PLAY_SERVICE_ACCOUNT", os.path.expanduser("~/.android/doyourwork-play-service-account.json"))
    if not os.path.isfile(key_path):
        sys.exit(f"play-upload: no service account key at {key_path}; see android/PlayStore/README.md")
    token = access_token(json.load(open(key_path, encoding="utf-8")))

    edit = call("POST", f"{API}/edits", b"{}", token=token)["id"]
    with open(a.aab, "rb") as f:
        code = call("POST", f"{UPLOAD}/edits/{edit}/bundles?uploadType=media", f.read(),
                    "application/octet-stream", token)["versionCode"]
    release = {"versionCodes": [str(code)], "status": "completed" if a.release else "draft",
               "releaseNotes": [{"language": "en-US", "text": notes}]}
    call("PUT", f"{API}/edits/{edit}/tracks/{a.track}",
         json.dumps({"track": a.track, "releases": [release]}).encode(), token=token)
    call("POST", f"{API}/edits/{edit}:commit", b"", token=token)
    state = "sent out" if a.release else "saved as a draft; press \"Send for review\" in the Play Console"
    print(f"Uploaded versionCode {code} to the {a.track} track with release notes, {state}.\n\n{notes}")


if __name__ == "__main__":
    main()
