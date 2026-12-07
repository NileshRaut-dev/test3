#!/usr/bin/env python3
"""Makes SITE_DOMAIN an A record for SITE_IP in a zone kept at name.com.

Without name.com credentials (a domain somebody else manages) it prints the
record to add by hand and leaves; the next step waits for it to appear.
Only the one record for SITE_DOMAIN is ever created or changed.
"""
import base64
import json
import os
import socket
import sys
import urllib.error
import urllib.request

API = os.environ.get("NAMECOM_API", "https://api.name.com").rstrip("/")
V = "/v4"


def need(name):
    v = os.environ.get(name, "").strip().lower().rstrip(".")
    if not v:
        sys.exit(f"The repository variable {name} is not set.")
    return v


def call(method, path, auth, body=None):
    req = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Basic " + auth, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        sys.exit(f"name.com refused ({method} {path.split('?')[0]}): HTTP {e.code} {e.read()[:300].decode(errors='replace')}")
    except OSError as e:
        sys.exit(f"name.com could not be reached: {e}")


def status(path, auth):
    """The HTTP status of a GET, and the start of its answer: for telling causes apart."""
    req = urllib.request.Request(API + path, headers={"Authorization": "Basic " + auth})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, r.read()[:300].decode(errors="replace")
    except urllib.error.HTTPError as e:
        return e.code, e.read()[:300].decode(errors="replace")
    except OSError as e:
        sys.exit(f"name.com could not be reached: {e}")


def main():
    domain, zone, ip = need("SITE_DOMAIN"), need("DNS_ZONE"), need("SITE_IP")
    if domain != zone and not domain.endswith("." + zone):
        sys.exit(f"{domain} is not inside the zone {zone}.")
    host = domain[: -len(zone)].rstrip(".")          # "" for the zone itself
    # A name that already points at the server needs nothing from name.com:
    # a record added by hand, or one made by an earlier deploy.
    try:
        now = sorted({i[4][0] for i in socket.getaddrinfo(domain, 80, socket.AF_INET, socket.SOCK_STREAM)})
    except OSError:
        now = []
    if now == [ip]:
        print(f"Already points at the server: {domain} A {ip}")
        return
    user, token = os.environ.get("NAMECOM_USERNAME", "").strip(), os.environ.get("NAMECOM_TOKEN", "").strip()
    if not user or not token:
        print(f"No DNS credentials: add this record where {zone} is managed, and this run continues when it appears:\n"
              f"    type A    name {host or '@'}    value {ip}")
        print(f"::notice title=DNS record needed::Add an A record: name {host or '@'} in {zone}, value {ip}")
        return
    auth = base64.b64encode(f"{user}:{token}".encode()).decode()
    # Say which of the usual causes it is, instead of name.com's bare "Permission Denied".
    # name.com has two API addresses (the older v4 and the newer core/v1): use whichever lets us in.
    global V
    hello, said = status("/v4/hello", auth)
    if hello in (401, 403):
        core, core_said = status("/core/v1/hello", auth)
        print(f"name.com answered: v4 HTTP {hello} {said.strip()[:120]} | core/v1 HTTP {core} {core_said.strip()[:120]}")
        if core == 200:
            V, hello = "/core/v1", 200
    if hello in (401, 403):
        # What the saved values look like, without showing them.
        looks = [f"the username has {len(user)} characters", f"the token has {len(token)} characters"]
        if "@" in user:
            looks.append("THE USERNAME IS AN EMAIL ADDRESS: name.com wants the account username instead")
        if user.endswith("-test"):
            looks.append("THE USERNAME ENDS IN -test: that is the practice pair, not production")
        if any(c.isspace() for c in user + token):
            looks.append("THERE IS A SPACE OR LINE BREAK INSIDE A VALUE")
        if len(token) != 40:
            looks.append("a name.com token is normally 40 characters")
        print("Saved values: " + "; ".join(looks) + ".")
        sys.exit("name.com does not accept this username and token (HTTP %d). Check that NAMECOM_USERNAME is the account's "
                 "username (not the email, and not the one ending in -test), that NAMECOM_TOKEN is the production token, and, "
                 "if the account uses two-step verification, that API access is switched on at name.com (Account, Settings, "
                 "API Token)." % hello)
    code, body = status(V + f"/domains/{zone}", auth)
    if code in (403, 404):
        mine = call("GET", V + "/domains?perPage=1000", auth).get("domains") or []
        sys.exit(f"The name.com account signs in fine, but {zone} is not one of its {len(mine)} domains (HTTP {code}). "
                 f"Use the token of the account that owns {zone}, or add the record there by hand: "
                 f"type A, name {host or '@'}, value {ip}.")
    records, page = [], 1
    while page:
        got = call("GET", V + f"/domains/{zone}/records?perPage=1000&page={page}", auth)
        records += got.get("records") or []
        page = got.get("nextPage") or 0
    mine = [r for r in records if (r.get("host") or "") == host]
    if any(r.get("type") == "CNAME" for r in mine):
        sys.exit(f"{domain} already has a CNAME record. Remove it at name.com first: I do not delete records.")
    a = [r for r in mine if r.get("type") == "A"]
    if len(a) > 1:
        sys.exit(f"{domain} has {len(a)} A records. Leave one at name.com: I do not delete records.")
    want = {"host": host, "type": "A", "answer": ip, "ttl": 300}
    if not a:
        call("POST", V + f"/domains/{zone}/records", auth, want)
        print(f"Created: {domain} A {ip}")
    elif a[0].get("answer") != ip:
        call("PUT", V + f"/domains/{zone}/records/{a[0]['id']}", auth, want)
        print(f"Updated: {domain} A {a[0].get('answer')} -> {ip}")
    else:
        print(f"Already right: {domain} A {ip}")


if __name__ == "__main__":
    main()
