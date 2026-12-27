#!/usr/bin/env python3
"""Generate the README architecture diagram, one SVG per colour scheme.

Two files rather than one self-switching file: GitHub strips <style> blocks
from inline SVG, so a `prefers-color-scheme` media query inside the document
is silently dropped. The README pairs them with <picture>, which GitHub does
honour.

  architecture-{light,dark}.svg — Azure Files taking Kerberos tickets from a
                                  Samba domain controller. The two never
                                  talk: they share one key, copied once.

Run:  python make_diagram.py
"""

import os

HERE = os.path.dirname(os.path.abspath(__file__))

FONT = "-apple-system, BlinkMacSystemFont, Segoe UI, Helvetica, Arial, sans-serif"

THEMES = {
    "dark": {
        "bg": "#0d1117", "panel": "#161b22", "text": "#e6edf3",
        "muted": "#8b949e", "line": "#58a6ff", "rule": "#30363d",
        "purple": "#c39be8", "green": "#3fb950", "blue": "#58a6ff",
        "amber": "#f2c163", "red": "#ff7b72", "navy": "#c8d6e8",
        "pink": "#f778ba",
    },
    "light": {
        "bg": "#ffffff", "panel": "#f6f8fa", "text": "#1f2328",
        "muted": "#59636e", "line": "#0969da", "rule": "#d1d9e0",
        "purple": "#8250df", "green": "#1a7f37", "blue": "#0969da",
        "amber": "#9a6700", "red": "#cf222e", "navy": "#475467",
        "pink": "#bf3989",
    },
}

# Lucide icon paths, on a 24-unit grid.
ICONS = {
    "globe": ['<circle cx="12" cy="12" r="10"/>',
              '<path d="M12 2a14.5 14.5 0 0 0 0 20 14.5 14.5 0 0 0 0-20"/>',
              '<path d="M2 12h20"/>'],
    "signpost": ['<path d="M12 13v8"/>', '<path d="M12 3v3"/>',
                 '<path d="M18 6a2 2 0 0 1 1.387.56l2.307 2.22a1 1 0 0 1 0 '
                 '1.44l-2.307 2.22A2 2 0 0 1 18 13H6a2 2 0 0 1-1.387-.56l-2.306'
                 '-2.22a1 1 0 0 1 0-1.44l2.306-2.22A2 2 0 0 1 6 6z"/>'],
    "lock": ['<rect width="18" height="11" x="3" y="11" rx="2" ry="2"/>',
             '<path d="M7 11V7a5 5 0 0 1 10 0v4"/>'],
    "server": ['<rect width="20" height="8" x="2" y="2" rx="2" ry="2"/>',
               '<rect width="20" height="8" x="2" y="14" rx="2" ry="2"/>',
               '<line x1="6" x2="6.01" y1="6" y2="6"/>',
               '<line x1="6" x2="6.01" y1="18" y2="18"/>'],
    "refresh": ['<path d="M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8"/>',
                '<path d="M21 3v5h-5"/>',
                '<path d="M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16"/>',
                '<path d="M8 16H3v5"/>'],
    "badge": ['<path d="M3.85 8.62a4 4 0 0 1 4.78-4.77 4 4 0 0 1 6.74 0 4 4 0 '
              '0 1 4.78 4.78 4 4 0 0 1 0 6.74 4 4 0 0 1-4.77 4.78 4 4 0 0 '
              '1-6.75 0 4 4 0 0 1-4.78-4.77 4 4 0 0 1 0-6.76Z"/>',
              '<path d="m9 12 2 2 4-4"/>'],
    "key": ['<path d="m15.5 7.5 2.3 2.3a1 1 0 0 0 1.4 0l2.1-2.1a1 1 0 0 0 '
            '0-1.4L19 4"/>', '<path d="m21 2-9.6 9.6"/>',
            '<circle cx="7.5" cy="15.5" r="5.5"/>'],
    "split": ['<path d="M16 3h5v5"/>', '<path d="M8 3H3v5"/>',
              '<path d="M12 22v-8.3a4 4 0 0 0-1.172-2.872L3 3"/>',
              '<path d="m15 9 6-6"/>'],
    "network": ['<rect x="16" y="16" width="6" height="6" rx="1"/>',
                '<rect x="2" y="16" width="6" height="6" rx="1"/>',
                '<rect x="9" y="2" width="6" height="6" rx="1"/>',
                '<path d="M5 16v-3a1 1 0 0 1 1-1h12a1 1 0 0 1 1 1v3"/>',
                '<path d="M12 12V8"/>'],
    "cloud": ['<path d="M17.5 19H9a7 7 0 1 1 6.71-9h1.79a4.5 4.5 0 1 1 0 9Z"/>'],
    "files": ['<path d="M20 7h-3a2 2 0 0 1-2-2V2"/>',
              '<path d="M9 18a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h7l4 4v10a2 2 0 0 '
              '1-2 2Z"/>', '<path d="M3 7.6v12.8A1.6 1.6 0 0 0 4.6 22h9.8"/>'],
}


def _esc(s):
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")



# ==============================================================================
# Layout
# ==============================================================================
#
# Green is the ticket, blue is SMB, amber dashes are the one-time key copy,
# grey is plain outbound traffic.
# ==============================================================================

AW, AH = 1720, 690
NH = 96                                    # node height
TITLE_PX, SUB_PX, EDGE_PX = 24, 16, 16

AZ_BOX = (15, 15, 1690, 660)               # x, y, w, h
VNET_BOX = (35, 65, 1150, 590)

# id: (x, y, width, colour key, icon, title, subtitle)
NODES = {
    "dc":      (100, 130, 420, "purple", "badge", "Samba AD DC",
                "mini-AD · KDC and DNS · no public IP"),
    "nat":     (810, 130, 345, "navy", "globe", "NAT gateway",
                "the DC's way out for packages"),
    "windows": (100, 370, 420, "blue", "server", "Windows Server 2025",
                "domain-joined · net use as a domain user"),
    "linux":   (100, 530, 420, "blue", "server", "Ubuntu 26.04",
                "SSSD-joined · mount.cifs sec=krb5"),
    "pe":      (810, 370, 345, "blue", "lock", "Private endpoint",
                "10.0.0.x · privatelink DNS"),
    "files":   (1290, 370, 385, "green", "files", "Azure Files",
                "SMB share · public access off"),
    "vault":   (1290, 530, 385, "navy", "key", "Key Vault",
                "the users' passwords, for you"),
}


def _r(nid):
    """Return (left, top, right, bottom, centre-x, centre-y) for a node."""
    x, y, w = NODES[nid][0], NODES[nid][1], NODES[nid][2]
    return x, y, x + w, y + NH, x + w / 2, y + NH / 2


# id: (path, colour key, label, label_x, label_y, anchor, dashed)
EDGES = {
    "e_win_tkt": (f"M310,{_r('windows')[1] - 5} V{_r('dc')[3] + 5}", "green",
                  "ticket", 300, 325, "end", False),
    "e_lin_tkt": (f"M{_r('linux')[0] - 5},{_r('linux')[5]} H65 "
                  f"V{_r('dc')[5]} H{_r('dc')[0] - 5}", "green",
                  "ticket", 75, 325, "start", False),
    "e_key":     (f"M{_r('files')[4]},{_r('files')[1] - 5} V275 H440 "
                  f"V{_r('dc')[3] + 5}", "amber",
                  "Kerberos key kerb1, copied once at setup",
                  800, 265, "middle", True),
    "e_win_smb": (f"M{_r('windows')[2] + 5},{_r('windows')[5]} "
                  f"H{_r('pe')[0] - 5}", "blue",
                  "SMB 3.1.1 + ticket", 665, 408, "middle", False),
    "e_lin_smb": (f"M{_r('linux')[2] + 5},{_r('linux')[5]} H{_r('pe')[4]} "
                  f"V{_r('pe')[3] + 5}", "blue",
                  "SMB 3.1.1 + ticket", 665, 568, "middle", False),
    "e_pe":      (f"M{_r('pe')[2] + 5},{_r('pe')[5]} H{_r('files')[0] - 5}",
                  "blue", "", 0, 0, "middle", False),
    "e_nat":     (f"M{_r('dc')[2] + 5},{_r('dc')[5]} H{_r('nat')[0] - 5}",
                  "navy", "", 0, 0, "middle", False),
}

ALT = ("Inside one VNet, a domain-joined Windows Server 2025 VM and an "
       "SSSD-joined Ubuntu 26.04 VM each get a Kerberos ticket from a Samba "
       "Active Directory domain controller, which has no public IP and goes "
       "out through a NAT gateway. The clients present the ticket over SMB "
       "3.1.1 to a private endpoint in front of an Azure Files share with "
       "public access off. Azure Files never contacts the domain controller: "
       "the only link between them is the Kerberos key kerb1, copied to the "
       "domain controller once at setup. A Key Vault keeps the users' "
       "passwords for people to look up.")


def node_svg(nid, t):
    """Render one service box: rounded panel, icon, title, subtitle."""
    x, y, w, key, icon, title, sub = NODES[nid]
    colour = t[key]
    scale = 1.25
    isz = 24 * scale
    ix, iy = x + 20, y + (NH - isz) / 2
    tx = x + 20 + isz + 14
    return "".join([
        f'<rect x="{x}" y="{y}" width="{w}" height="{NH}" rx="10" ry="10" '
        f'fill="{t["panel"]}" stroke="{colour}" stroke-width="2"/>',
        f'<g transform="translate({ix},{iy}) scale({scale})" fill="none" '
        f'stroke="{colour}" stroke-width="2" stroke-linecap="round" '
        f'stroke-linejoin="round">' + "".join(ICONS[icon]) + "</g>",
        f'<text x="{tx}" y="{y + NH/2 - 4}" font-family="{FONT}" '
        f'font-size="{TITLE_PX}" font-weight="600" fill="{t["text"]}">{title}</text>',
        f'<text x="{tx}" y="{y + NH/2 + 22}" font-family="{FONT}" '
        f'font-size="{SUB_PX}" fill="{t["muted"]}">{_esc(sub)}</text>',
    ])


def edge_svg(eid, t):
    """Render one arrow plus its label."""
    d, key, label, lx, ly, anchor, dashed = EDGES[eid]
    colour = t[key]
    dash = ' stroke-dasharray="7 6"' if dashed else ""
    out = (f'<path d="{d}" fill="none" stroke="{colour}" stroke-width="2"'
           f'{dash} marker-end="url(#a_{eid})"'
           + (f' marker-start="url(#a_{eid})"' if key in ("green", "blue") else "")
           + "/>")
    if label:
        out += (f'<text x="{lx}" y="{ly}" text-anchor="{anchor}" '
                f'font-family="{FONT}" font-size="{EDGE_PX}" font-weight="600" '
                f'fill="{colour}">{_esc(label)}</text>')
    return out


def _box(box, label, t, dashed):
    x, y, w, h = box
    dash = ' stroke-dasharray="10 8"' if dashed else ""
    return (f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="14" '
            f'fill="none" stroke="{t["rule"]}" stroke-width="2"{dash}/>'
            f'<text x="{x + 20}" y="{y + 30}" font-family="{FONT}" '
            f'font-size="18" font-weight="600" fill="{t["muted"]}">'
            f'{_esc(label)}</text>')


def build_architecture(t):
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{AW}" height="{AH}" '
           f'viewBox="0 0 {AW} {AH}" role="img" '
           f'aria-label="{ALT}">', "<defs>"]
    for eid, spec in EDGES.items():
        out.append(
            f'<marker id="a_{eid}" viewBox="0 0 10 10" refX="9" refY="5" '
            f'markerWidth="5" markerHeight="5" orient="auto-start-reverse">'
            f'<path d="M0,0 L10,5 L0,10 z" fill="{t[spec[1]]}"/></marker>')
    out.append("</defs>")
    out.append(f'<rect width="{AW}" height="{AH}" fill="{t["bg"]}"/>')

    out.append(_box(AZ_BOX, "Azure · centralus", t, dashed=True))
    out.append(_box(VNET_BOX, "VNet 10.0.0.0/23", t, dashed=True))
    for eid in EDGES:
        out.append(edge_svg(eid, t))
    for nid in NODES:
        out.append(node_svg(nid, t))
    out.append("</svg>")
    return "".join(out)


def main():
    for name, theme in THEMES.items():
        path = os.path.join(HERE, f"architecture-{name}.svg")
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(build_architecture(theme))
        print(f"  architecture-{name}.svg")


if __name__ == "__main__":
    main()
