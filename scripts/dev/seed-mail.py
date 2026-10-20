#!/usr/bin/env python3
"""Fill the local test Dovecot (scripts/dev/mail-server.sh) with sample mail.

Wipes and refills INBOX plus a few folders for user `testuser`: plain text,
HTML newsletters with remote images and a tracking pixel, a cid: inline
image, a three-message thread and a Latin-1 message, spread over two weeks.
"""
import imaplib
import random
import ssl
import struct
import time
import zlib
from email.message import EmailMessage
from email.utils import format_datetime, make_msgid
from datetime import datetime, timedelta, timezone

HOST, PORT, USER, PASSWORD = "127.0.0.1", 10993, "testuser", "pass"
ME = "testuser@hermes.test"
NOW = datetime.now(timezone.utc).astimezone()
random.seed(7)


def png(width=240, height=80):
    rows = b""
    for y in range(height):
        rows += b"\x00" + b"".join(
            bytes((40 + x * 200 // width, 90 + y * 120 // height, 200, 255)) for x in range(width)
        )

    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body))

    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


def base(sender, subject, when, to=ME, msgid=None, reply_to=None):
    m = EmailMessage()
    m["From"] = sender
    m["To"] = to
    m["Subject"] = subject
    m["Date"] = format_datetime(when)
    m["Message-ID"] = msgid or make_msgid(domain="hermes.test")
    if reply_to:
        m["In-Reply-To"] = reply_to
        m["References"] = reply_to
    return m


def plain(sender, subject, when, text, **kw):
    m = base(sender, subject, when, **kw)
    m.set_content(text)
    return m


def newsletter(sender, subject, when, headline, paragraphs):
    m = base(sender, subject, when)
    m["List-Unsubscribe"] = "<https://news.example.com/unsubscribe?u=1>"
    body = "".join(f"<p style='font-size:16px;line-height:1.5;color:#333'>{p}</p>" for p in paragraphs)
    html = f"""<html><head><style>.card{{background:#fff;border-radius:12px;padding:24px}}</style></head>
<body style="background:#f2f3f7;margin:0;padding:24px;font-family:Helvetica,Arial,sans-serif">
<table width="100%" cellpadding="0" cellspacing="0"><tr><td align="center">
<table width="600" class="card" cellpadding="0" cellspacing="0" style="background:#fff">
<tr><td><img src="https://images.example.com/banner.png" width="552" height="160" alt="Banner"></td></tr>
<tr><td><h1 style="font-size:28px;color:#111">{headline}</h1>{body}
<p><a href="https://news.example.com/read?id=42" style="background:#3b5bdb;color:#fff;padding:12px 20px;border-radius:6px;text-decoration:none">Read more</a></p>
<p style="font-size:12px;color:#888">You get this because you subscribed. <a href="https://news.example.com/unsubscribe">Unsubscribe</a></p>
</td></tr></table></td></tr></table>
<img src="https://track.example.com/open.gif?u=1" width="1" height="1" alt="">
</body></html>"""
    m.set_content("\n\n".join([headline] + paragraphs))
    m.add_alternative(html, subtype="html")
    return m


def receipt_with_logo(when):
    m = base("Halden Coffee <orders@halden.example>", "Your order has shipped", when)
    m.set_content("Good news, your order #HC-20841 is on its way.")
    html = """<html><body style="font-family:Georgia,serif;color:#222;padding:12px">
<img src="cid:logo@halden" alt="Halden Coffee" width="240" height="80">
<h2>Your order has shipped</h2>
<table cellpadding="6" style="border-collapse:collapse">
<tr><td>1 &times; Ethiopia Guji, 250 g</td><td align="right">&pound;11.50</td></tr>
<tr><td>1 &times; Colombia Huila, 250 g</td><td align="right">&pound;10.00</td></tr>
<tr style="border-top:1px solid #ccc"><td><b>Total</b></td><td align="right"><b>&pound;21.50</b></td></tr>
</table><p>Track it any time from your account.</p></body></html>"""
    m.add_alternative(html, subtype="html")
    m.get_payload()[1].add_related(png(), "image", "png", cid="<logo@halden>")
    m.add_attachment(b"%PDF-1.4\n% sample invoice\n", maintype="application", subtype="pdf",
                     filename="invoice-HC-20841.pdf")
    return m


def latin1(when):
    m = base("Ana Müller <ana@example.de>", "Grüße aus München", when)
    m.set_content("Hallo! Schöne Grüße aus München. Wir sehen uns nächste Woche.\n\nAna",
                  charset="iso-8859-1")
    return m


def probe(when):
    """Every way an email loads remote content, aimed at a local logger
    (python3 -m http.server 8765) so a blocked load shows as no request."""
    m = base("Privacy Probe <probe@hermes.test>", "Remote content probe", when)
    m.set_content("Probe.")
    base_url = "http://127.0.0.1:8765"
    m.add_alternative(f"""<html><head>
<link rel="stylesheet" href="{base_url}/style.css">
<style>@import url({base_url}/import.css); .bg {{ background: url({base_url}/bg.png) }}
@font-face {{ font-family: X; src: url({base_url}/font.woff) }}</style></head>
<body><h2>Remote content probe</h2>
<p>Below: an image, a srcset, a CSS background, a stylesheet, a font, an iframe and a script.</p>
<img src="{base_url}/img.png" width="120" height="40" alt="img">
<img srcset="{base_url}/srcset.png 2x" alt="srcset">
<div class="bg" style="height:20px">background</div>
<iframe src="{base_url}/frame.html" width="200" height="40"></iframe>
<script src="{base_url}/script.js"></script>
<p><a href="{base_url}/link">A link (opens in the browser)</a></p>
</body></html>""", subtype="html")
    return m


def at(days, hour, minute=0):
    return (NOW - timedelta(days=days)).replace(hour=hour, minute=minute, second=0, microsecond=0)


def inbox():
    msgs = []
    first = make_msgid(domain="hermes.test")
    second = make_msgid(domain="hermes.test")
    msgs.append(plain("Sam Rivera <sam@example.org>", "Dinner on Saturday?", at(0, 8, 57),
                      "Are you free on Saturday? 7:30 at the usual place.", msgid=first))
    msgs.append(plain(f"Test User <{ME}>", "Re: Dinner on Saturday?", at(0, 9, 20),
                      "Sounds good, see you there!", to="sam@example.org", msgid=second, reply_to=first))
    msgs.append(plain("Sam Rivera <sam@example.org>", "Re: Dinner on Saturday?", at(0, 9, 41),
                      "7:30 it is. See you there!", reply_to=second))
    msgs.append(newsletter("Field Notes <hello@fieldnotes.example>", "Field Notes #112: the quiet interface",
                           at(1, 23, 37), "The quiet interface",
                           ["The best tools disappear while you work.",
                            "This week: why hairlines beat shadows, and a short history of the sidebar."]))
    msgs.append(receipt_with_logo(at(4, 11, 17)))
    msgs.append(latin1(at(2, 15, 5)))
    msgs.append(probe(at(0, 7, 30)))
    msgs.append(plain("Grace Bell <grace@lettings.example>", "Lease renewal for Flat 3", at(6, 14, 17),
                      "Dear Test,\n\nYour tenancy at Flat 3 comes up for renewal next month."
                      " Let me know if you would like to stay on.\n\nGrace"))
    senders = ["GitHub <noreply@github.example>", "Linear <notify@linear.example>",
               "Cloudflare <no-reply@cloudflare.example>", "Mum <mum@family.example>",
               "Jordan Lee <jordan@example.net>", "Calendar <calendar@example.com>"]
    subjects = ["CI passed on release/0.1", "Sprint 24 is ready to review", "Your weekly traffic report",
                "Photos from the weekend", "Quick question about the draft", "Invitation: Product review"]
    for i in range(30):
        days = 1 + i // 3
        who = senders[i % len(senders)]
        subject = subjects[i % len(subjects)] + ("" if i < 6 else f" ({i})")
        when = at(days, 7 + (i * 5) % 14, (i * 13) % 60)
        if i % 3 == 0:
            msgs.append(newsletter(who, subject, when, subject,
                                   ["Here is what changed since last time.", "Thanks for reading."]))
        else:
            msgs.append(plain(who, subject, when, f"Message {i} body.\n\nNothing important, just filler text."))
    return msgs


def main():
    ctx = ssl.create_default_context()
    ctx.check_hostname = False
    ctx.verify_mode = ssl.CERT_NONE
    imap = imaplib.IMAP4_SSL(HOST, PORT, ssl_context=ctx)
    imap.login(USER, PASSWORD)
    for folder in ["Archive", "Receipts", "Projects", "Projects/Hermes", "Sent", "Trash"]:
        imap.create(folder)
    for folder in ["INBOX", "Receipts", "Projects/Hermes"]:
        _, data = imap.select(folder)
        if int(data[0]) > 0:
            imap.store("1:*", "+FLAGS", "\\Deleted")
            imap.expunge()
    messages = inbox()
    for m in messages:
        when = time.mktime(datetime.strptime(m["Date"], "%a, %d %b %Y %H:%M:%S %z").timetuple())
        flags = "(\\Seen)" if random.random() < 0.6 else "()"
        imap.append("INBOX", flags, imaplib.Time2Internaldate(when), m.as_bytes())
    imap.append("Receipts", "(\\Seen)", None, receipt_with_logo(at(9, 10)).as_bytes())
    imap.append("Projects/Hermes", "()", None,
                plain("Ada <ada@example.org>", "Hermes spike notes", at(3, 16), "Notes attached.").as_bytes())
    imap.logout()
    print(f"seeded {len(messages)} inbox messages")


if __name__ == "__main__":
    main()
