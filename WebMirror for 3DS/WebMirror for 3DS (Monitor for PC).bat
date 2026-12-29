@(where py >nul 2>nul) && (py -x "%~f0" & pause & exit /b) || (python -x "%~f0" & pause & exit /b)
import subprocess, sys, socket
try:
    import numpy, PIL, playwright
except ImportError:
    subprocess.check_call([sys.executable, "-m", "pip", "install", "playwright", "pillow", "numpy"])
subprocess.check_call([sys.executable, "-m", "playwright", "install", "chromium"])
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.connect(("8.8.8.8", 80))
print("IP a taper sur la 3DS :", s.getsockname()[0])
s.close()
import time, urllib.request
import io, socket, struct, sys, zlib, threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import quote_plus, parse_qs
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from playwright.sync_api import sync_playwright

PORT = 5000
RANGS = ["1234567890", "azertyuiop", "qsdfghjklm", "wxcvbn.-/@"]
SPECIALES = [("URL", 0, 56), ("MAJ", 56, 112), ("ESPACE", 112, 208), ("EFF", 208, 260), ("OK", 260, 320)]
POLICE = ImageFont.load_default(16)
etat = {"maj": False, "url": False, "texte": ""}

demande = {"url": None}
FORMULAIRE = """<meta charset=utf-8><meta name=viewport content="width=device-width">
<body style="font-family:sans-serif;text-align:center;padding:2em">
<h1>WebMirror for 3DS</h1><form method=post>
<input name=url placeholder="Site ou recherche" style="font-size:1.2em;width:90%">
<p><button style="font-size:1.2em">Afficher sur la 3DS</button></form>"""

class Site(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.end_headers()
        self.wfile.write(FORMULAIRE.encode())

    def do_POST(self):
        corps = self.rfile.read(int(self.headers.get("Content-Length", 0))).decode()
        demande["url"] = parse_qs(corps).get("url", [""])[0]
        self.do_GET()

NETLIFY = "https://webmirrorfor3ds.netlify.app"
suivi = {"id": None}

def suivre():
    vu = None
    while True:
        time.sleep(3)
        if not suivi["id"]:
            continue
        try:
            adresse = NETLIFY + "/api/site?id=" + suivi["id"]
            url = urllib.request.urlopen(adresse, timeout=10).read().decode()
            if url and (suivi["id"], url) != vu:
                vu = (suivi["id"], url)
                demande["url"] = url
        except Exception as e:
            print("Netlify :", e)

def saisir_lien():
    while True:
        try:
            texte = input().strip()
        except EOFError:
            return
        if not texte:
            continue
        if len(texte) == 8 and texte.isdigit():
            suivi["id"] = texte
            print("Code enregistre :", texte)
        else:
            suivi["id"] = None
            demande["url"] = texte
            print("Lien envoye :", texte)

def vers_3ds(img):
    a = np.asarray(img.transpose(Image.Transpose.ROTATE_270), dtype=np.uint16)
    p = ((a[..., 0] >> 3) << 11) | ((a[..., 1] >> 2) << 5) | (a[..., 2] >> 3)
    return p.astype("<u2").tobytes()

def touches():
    for r, rang in enumerate(RANGS):
        for c, car in enumerate(rang):
            yield car.upper() if etat["maj"] else car, (c * 32, 40 + r * 40, c * 32 + 32, 80 + r * 40)
    for nom, x0, x1 in SPECIALES:
        yield nom, (x0, 200, x1, 240)

def clavier():
    img = Image.new("RGB", (320, 240), (25, 30, 45))
    d = ImageDraw.Draw(img)
    titre = "Adresse : " + etat["texte"][-28:] + "_" if etat["url"] else "Clavier (URL = changer de site)"
    d.text((6, 20), titre, font=POLICE, fill="white", anchor="lm")
    for nom, (x0, y0, x1, y1) in touches():
        actif = (nom == "MAJ" and etat["maj"]) or (nom == "URL" and etat["url"])
        d.rounded_rectangle((x0 + 1, y0 + 1, x1 - 2, y1 - 2), 5, fill=(60, 120, 230) if actif else (70, 78, 100))
        d.text(((x0 + x1) / 2, (y0 + y1) / 2), nom, font=POLICE, fill="white", anchor="mm")
    return img

def aller(page, texte):
    texte = texte.strip()
    if not texte:
        return
    if not texte.startswith(("http://", "https://")):
        if "." in texte and " " not in texte:
            texte = "https://" + texte
        else:
            texte = "https://duckduckgo.com/?q=" + quote_plus(texte)
    try:
        page.goto(texte, wait_until="domcontentloaded", timeout=15000)
    except Exception as e:
        print("Erreur :", e)

def appui(page, x, y):
    for nom, (x0, y0, x1, y1) in touches():
        if not (x0 <= x < x1 and y0 <= y < y1):
            continue
        if nom == "URL":
            etat["url"], etat["texte"] = not etat["url"], ""
        elif nom == "MAJ":
            etat["maj"] = not etat["maj"]
        elif nom == "OK":
            if etat["url"]:
                etat["url"] = False
                t = etat["texte"]
                if len(t) == 8 and t.isdigit():
                    suivi["id"] = t
                else:
                    suivi["id"] = None
                    aller(page, t)
            else:
                page.keyboard.press("Enter")
        elif nom == "EFF":
            if etat["url"]:
                etat["texte"] = etat["texte"][:-1]
            else:
                page.keyboard.press("Backspace")
        else:
            car = " " if nom == "ESPACE" else nom
            if etat["url"]:
                etat["texte"] += car
            else:
                page.keyboard.type(car)
        return

def clavier():
    img = Image.new("RGB", (320, 240), (25, 30, 45))
    d = ImageDraw.Draw(img)
    for i, t in enumerate(["X : adresse ou ID", "Y : ecrire dans la page", "Stick : souris   A : cliquer",
                           "B : retour   SELECT : recharger", "START : accueil"]):
        d.text((160, 50 + i * 35), t, font=POLICE, fill="white", anchor="mm")
    return img

def capture(page):
    img = Image.open(io.BytesIO(page.screenshot())).convert("RGB")
    return vers_3ds(img.resize((400, 240), Image.Resampling.LANCZOS)) + vers_3ds(clavier())

def lire(conn, n):
    data = b""
    while len(data) < n:
        bout = conn.recv(n - len(data))
        if not bout:
            raise ConnectionError("3DS deconnectee")
        data += bout
    return data

def session(conn, contexte):
    derniere = None
    while True:
        cmd, a, b = struct.unpack("<chh", lire(conn, 5))
        texte = lire(conn, a).decode("utf-8", "ignore") if cmd in (b"U", b"K") else ""
        page = contexte.pages[-1]
        try:
            if demande["url"]:
                url, demande["url"] = demande["url"], None
                aller(page, url)
            if cmd == b"F":
                image = capture(page)
                paquet = zlib.compress(image, 1) if image != derniere else b""
                derniere = image
                conn.sendall(struct.pack("<I", len(paquet)) + paquet)
            elif cmd == b"T": page.mouse.click(a, b)
            elif cmd == b"M": page.mouse.move(a, b)
            elif cmd == b"S": page.mouse.wheel(0, a)
            elif cmd == b"K":
                page.keyboard.type(texte)
                page.keyboard.press("Enter")
            elif cmd == b"U":
                suit = "suivi" in globals()
                if suit and len(texte) == 8 and texte.isdigit():
                    suivi["id"] = texte
                else:
                    if suit:
                        suivi["id"] = None
                    aller(page, texte)
            elif cmd == b"B": page.go_back(timeout=10000)
            elif cmd == b"R": page.reload(timeout=15000)
        except ConnectionError:
            raise
        except Exception as e:
            print("Erreur :", e)
            if cmd == b"F":
                conn.sendall(struct.pack("<I", 0))

def main():
    with sync_playwright() as pw:
        contexte = pw.chromium.launch().new_context(viewport={"width": 800, "height": 480})
        aller(contexte.new_page(), sys.argv[1] if len(sys.argv) > 1 else "fr.wikipedia.org")
        web = ThreadingHTTPServer(("0.0.0.0", 8080), Site)
        threading.Thread(target=web.serve_forever, daemon=True).start()
        print("Site de commande : http://IP_DU_PC:8080")
        threading.Thread(target=suivre, daemon=True).start()
        serveur = socket.socket()
        serveur.bind(("0.0.0.0", PORT))
        serveur.listen(1)
        print("Colle le lien du site ici puis Entree (a tout moment).")
        threading.Thread(target=saisir_lien, daemon=True).start()
        print(f"En attente de la 3DS sur le port {PORT}...")
        while True:
            conn, adresse = serveur.accept()
            print("3DS connectee :", adresse[0])
            try:
                with conn:
                    session(conn, contexte)
            except OSError as e:
                print(e)

if __name__ == "__main__":
    main()
