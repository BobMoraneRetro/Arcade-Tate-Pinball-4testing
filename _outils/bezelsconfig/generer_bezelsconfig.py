# Génère les xml de _gamemedia\_bezelsconfig (position et taille de la vidéo
# de gameplay) pour chaque bezel de _gamemedia\_bezels.
#
# Sources, par ordre de priorité :
#   1. fichiers .lay MAME (balise <screen> de la vue la plus proche du PNG)
#   2. fichiers .cfg RetroArch (custom_viewport_*)
#   3. zone transparente mesurée dans le PNG du bezel
# Les sources sont comparées entre elles ; les cas douteux sont listés dans le
# rapport et dessinés dans les planches de contrôle (dossier controle).
#
# Un xml déjà présent n'est jamais modifié ni supprimé.
#
# Usage :
#   python generer_bezelsconfig.py            # Mode test (rien n'est créé dans le thème)
#   python generer_bezelsconfig.py --creer    # Crée les xml manquants
#   python generer_bezelsconfig.py --lay "..." --cfg "..."   # Autres dossiers sources
#   python generer_bezelsconfig.py --ajouter-reflet kinst 88games   # Ajoute ou met à jour le reflet de ces xml
#   python generer_bezelsconfig.py --ajouter-reflet                 # ... de tous les xml
#
# Nécessite : pip install pillow numpy scipy

import argparse
import glob
import os
import re
import sys
import xml.etree.ElementTree as ET

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
THEME_DIR = os.path.normpath(os.path.join(SCRIPT_DIR, "..", ".."))
BEZELS_DIR = os.path.join(THEME_DIR, "_gamemedia", "_bezels")
CONFIG_DIR = os.path.join(THEME_DIR, "_gamemedia", "_bezelsconfig")
CONTROLE_DIR = os.path.join(SCRIPT_DIR, "controle")
RAPPORT = os.path.join(SCRIPT_DIR, "rapport_bezelsconfig.txt")

LAY_DIR = r"A:\@media\---- Vertical ressource\VA All Games MAME"
CFG_DIR = r"A:\@media\---- Vertical ressource\VA All Games RetroArch"

ACCORD = 0.005   # deux sources sont d'accord en dessous de cet écart
TOLERANCE = 0.02  # au-delà de cet écart avec le PNG, le jeu est à contrôler
TOLERANCE_ACCORD = 0.05  # idem quand lay et cfg sont d'accord

# Même structure que les xml faits à la main (kinst.xml)
MODELE = """<?xml version="1.0" encoding="UTF-8"?>
<theme>
	<formatVersion>7</formatVersion>
	<customView name="arcadetate, arcadetateroue, arcadetategrille, arcadefiche, arcadeficheroue, arcadefichegrille">
		<image name="bezels" extra="true">
			<autoFade>false</autoFade>
			<linearSmooth>true</linearSmooth>
			<path>"${{bobmediapath}}/_gamemedia/_bezels/" + stem({{game:rom}}) + ".png"</path>
			<pos>0.5 0.5</pos>
			<origin>0.5 0.5</origin>
			<maxSize>1 1</maxSize>
			<zIndex>999</zIndex>
			<storyboard event="open">
				<animation property="opacity" from="0" to="1" duration="150" mode="easeOut"/>
			</storyboard>
			<storyboard event="activateNext">
				<animation property="opacity" from="0" to="1" duration="150" mode="easeOut"/>
			</storyboard>
			<storyboard event="activatePrev">
				<animation property="opacity" from="0" to="1" duration="150" mode="easeOut"/>
			</storyboard>
		</image>
		<!-- source : {source} -->
		<video name="gameplaydedicated" extra="true">
			<pos>{px} {py}</pos>
			<size>{sw} {sh}</size>
			<path>({{game:video}})</path>
			<origin>0.5 0.5</origin>
			<zIndex>2</zIndex>
			<delay>0</delay>
			<effect>none</effect>
{reflet}		</video>
	</customView>
</theme>
"""

# Cadre et reflets de l'écran (option « refletecran » du menu, shader reflet_ecran.glsl)
#   non = rien, reflets = reflets sur le cadre du bezel, cadre = cadre dessiné à angles droits + reflets,
#   cadrearrondi = cadre dessiné à coins arrondis + reflets
REFLET_BANDE = 0.06    # largeur du reflet, en fraction de la largeur de l'écran
REFLET_FLOU = 0.02     # rayon du flou, idem
REFLET_FORCE = 0.45    # intensité des reflets sur le bezel (0 à 1)
REFLET_RETRAIT = 0.01  # marge prise dans l'écran pour ne pas refléter le bord du bezel
CADRE_FORCE = 0.6      # intensité des reflets sur le cadre dessiné
CADRE_MIN, CADRE_MAX = 0.015, 0.06  # épaisseur du cadre dessiné, bornée (fraction de la largeur de l'écran)
CADRE_RAYON = 0.035    # rayon des coins de l'écran pour le choix « cadrearrondi » (les autres : angles droits)
CADRE_COULEUR = (0.07, 0.07, 0.08)
CADRE_LUMIERE = 0.35
CADRE_VITRE = 0.035
RATIO_ECRAN = 1080 / 1920  # largeur / hauteur de l'écran du thème

# Ajouté à la fin de la vidéo : avec l'option, la vidéo passe au-dessus du bezel, agrandie de la bande
# du cadre, et son shader redessine l'image dans l'écran et dessine le cadre ou les reflets autour.
# Le shader fait partie de la vidéo : il s'estompe avec elle quand la liste défile.
DEBUT_REFLET = "<!-- refletecran : debut (genere par generer_bezelsconfig.py) -->"
FIN_REFLET = "<!-- refletecran : fin -->"

MODELE_REFLET = """			""" + DEBUT_REFLET + """
			<pos ifSubset="refletecran:reflets|cadre|cadrearrondi">{zx:.4f} {zy:.4f}</pos>
			<size ifSubset="refletecran:reflets|cadre|cadrearrondi">{w:.4f} {h:.4f}</size>
			<zIndex ifSubset="refletecran:reflets|cadre|cadrearrondi">1000</zIndex>
{shader_reflets}{shader_cadre}{shader_arrondi}			""" + FIN_REFLET + """
"""

MODELE_SHADER = """			<shader ifSubset="refletecran:{mode}">
				<path>${{themePath}}/_common/shaders/reflet_ecran.glsl</path>
				<ecranX0>{ex0:.4f}</ecranX0>
				<ecranY0>{ey0:.4f}</ecranY0>
				<ecranX1>{ex1:.4f}</ecranX1>
				<ecranY1>{ey1:.4f}</ecranY1>
				<cadre>{cadre}</cadre>
				<bande>{bande:.4f}</bande>
				<force>{force}</force>
				<flou>{flou}</flou>
				<retrait>{retrait}</retrait>
				<rayon>{rayon}</rayon>
				<couleurR>{cr}</couleurR>
				<couleurV>{cv}</couleurV>
				<couleurB>{cb}</couleurB>
				<lumiere>{lumiere}</lumiere>
				<vitre>{vitre}</vitre>
			</shader>
"""


def epaisseur_cadre(png, rect):
    """Épaisseur du cadre sombre du bezel autour du rectangle (cx, cy, w, h), en fraction de la largeur
    de l'écran : on part du bord de l'écran vers l'extérieur jusqu'au décor (clair, coloré ou transparent)."""
    if not png or not os.path.isfile(png):
        return CADRE_MAX
    im = np.asarray(Image.open(png).convert("RGBA")).astype(np.float32) / 255
    H, W = im.shape[:2]
    cx, cy, sw, sh = rect
    x0, x1, y0, y1 = (cx - sw / 2) * W, (cx + sw / 2) * W, (cy - sh / 2) * H, (cy + sh / 2) * H
    larg = x1 - x0
    limite = int(CADRE_MAX * larg) + 1
    mesures = []
    for k in np.linspace(0.2, 0.8, 13):
        for depart, pas in (((x0, y0 + k * (y1 - y0)), (-1, 0)), ((x1, y0 + k * (y1 - y0)), (1, 0)),
                            ((x0 + k * (x1 - x0), y0), (0, -1)), ((x0 + k * (x1 - x0), y1), (0, 1))):
            n = limite
            for i in range(2, limite):
                x, y = int(depart[0] + pas[0] * i), int(depart[1] + pas[1] * i)
                if not (0 <= x < W and 0 <= y < H):
                    n = i
                    break
                r, g, b, a = im[y, x]
                if a < 0.5 or max(r, g, b) > 0.35 or max(r, g, b) - min(r, g, b) > 0.15:
                    n = i
                    break
            mesures.append(n)
    return float(np.clip(np.percentile(mesures, 20) / larg, CADRE_MIN, CADRE_MAX))


def zone_visible(geo, png):
    """Rectangle de la vidéo réduit à la partie visible à travers le bezel (zone transparente du PNG)"""
    trou = mesurer_trou(png) if png and os.path.isfile(png) else None
    if not trou:
        return geo
    cx, cy, sw, sh = geo
    tx, ty, tw, th = trou[:4]
    x0, x1 = max(cx - sw / 2, tx - tw / 2), min(cx + sw / 2, tx + tw / 2)
    y0, y1 = max(cy - sh / 2, ty - th / 2), min(cy + sh / 2, ty + th / 2)
    # Zone transparente sans rapport avec la vidéo (PNG sans vitre, décor ouvert) : on garde la vidéo
    if x1 <= x0 or y1 <= y0 or (x1 - x0) * (y1 - y0) < 0.5 * sw * sh:
        return geo
    return ((x0 + x1) / 2, (y0 + y1) / 2, x1 - x0, y1 - y0)


def bloc_reflet(geo, png=None):
    """Propriétés à ajouter à la vidéo : zone agrandie couvrant la partie visible de l'écran plus la
    bande de reflet ou le cadre (sans sortir de l'écran du thème) et un shader par mode"""
    cx, cy, sw, sh = zone_visible(geo, png)
    epaisseur = epaisseur_cadre(png, (cx, cy, sw, sh))
    marge = max(REFLET_BANDE, epaisseur)
    mx = marge * sw
    my = marge * sw * RATIO_ECRAN
    x0, y0 = max(cx - sw / 2 - mx, 0.0), max(cy - sh / 2 - my, 0.0)
    x1, y1 = min(cx + sw / 2 + mx, 1.0), min(cy + sh / 2 + my, 1.0)
    w, h = x1 - x0, y1 - y0
    commun = dict(
        ex0=(cx - sw / 2 - x0) / w, ey0=(cy - sh / 2 - y0) / h,
        ex1=(cx + sw / 2 - x0) / w, ey1=(cy + sh / 2 - y0) / h,
        flou=REFLET_FLOU, retrait=REFLET_RETRAIT,
        cr=CADRE_COULEUR[0], cv=CADRE_COULEUR[1], cb=CADRE_COULEUR[2],
        lumiere=CADRE_LUMIERE, vitre=CADRE_VITRE)
    return MODELE_REFLET.format(
        zx=(x0 + x1) / 2, zy=(y0 + y1) / 2, w=w, h=h,
        shader_reflets=MODELE_SHADER.format(mode="reflets", cadre=0, bande=REFLET_BANDE, force=REFLET_FORCE, rayon=0, **commun),
        shader_cadre=MODELE_SHADER.format(mode="cadre", cadre=1, bande=epaisseur, force=CADRE_FORCE, rayon=0, **commun),
        shader_arrondi=MODELE_SHADER.format(mode="cadrearrondi", cadre=1, bande=epaisseur, force=CADRE_FORCE,
                                            rayon=CADRE_RAYON, **commun))


def ajouter_reflet(chemin, png=None):
    """Ajoute (ou remplace) le cadre et les reflets dans la vidéo d'un xml existant, d'après la position
    de sa vidéo et le PNG du bezel. Renvoie False si le xml n'a pas de vidéo."""
    texte = open(chemin, encoding="utf-8", newline="").read()
    # Ces blocs sont générés par cet outil : on peut les remplacer sans risque
    texte = re.sub(r'[ \t]*<screenshader name="refletecran".*?</screenshader>\r?\n', "", texte, flags=re.S)
    texte = re.sub(r'[ \t]*' + re.escape(DEBUT_REFLET) + r'.*?' + re.escape(FIN_REFLET) + r'\r?\n', "", texte, flags=re.S)
    video = re.search(r'<video name="gameplaydedicated".*?</video>', texte, re.S)
    if not video:
        return False
    # Ignore les lignes commentées (<!-- <pos>...</pos> -->)
    actif = re.sub(r"<!--.*?-->", "", video.group(0), flags=re.S)
    pos = re.search(r"<pos>\s*([\d.]+)\s+([\d.]+)\s*</pos>", actif)
    taille = re.search(r"<size>\s*([\d.]+)\s+([\d.]+)\s*</size>", actif)
    if not pos or not taille:
        return False
    geo = (float(pos.group(1)), float(pos.group(2)), float(taille.group(1)), float(taille.group(2)))
    nl = "\r\n" if "\r\n" in texte else "\n"
    bloc = bloc_reflet(geo, png).replace("\n", nl)
    # Insertion juste avant </video>, au début de sa ligne
    fin = texte.rindex("\n", 0, video.end() - len("</video>")) + 1
    with open(chemin, "w", encoding="utf-8", newline="") as f:
        f.write(texte[:fin] + bloc + texte[fin:])
    return True


# ---------------------------------------------------------------- lecture des sources

def lire_lays(dossier):
    """nom de rom (minuscules) -> liste de (nom de vue, (cx, cy, w, h))"""
    lays = {}
    for chemin in glob.glob(os.path.join(dossier, "**", "*.lay"), recursive=True):
        if "__MACOSX" in chemin or "_Archive" in chemin:
            continue
        nom = os.path.splitext(os.path.basename(chemin))[0].lower()
        try:
            vues = lire_lay(chemin)
        except Exception as e:
            print(f"  lay illisible {chemin} : {e}")
            continue
        lays.setdefault(nom, []).extend(vues)
    return lays


def bornes(b):
    """<bounds> en (x, y, largeur, hauteur) ; accepte aussi left/top/right/bottom"""
    if b.get("left") is not None or b.get("right") is not None:
        x, y = float(b.get("left", 0)), float(b.get("top", 0))
        return (x, y, float(b.get("right", 1)) - x, float(b.get("bottom", 1)) - y)
    return (float(b.get("x", 0)), float(b.get("y", 0)), float(b.get("width", 1)), float(b.get("height", 1)))


def lire_lay(chemin):
    texte = open(chemin, encoding="utf-8", errors="replace").read()
    texte = re.sub(r"<!--.*?-->", "", texte, flags=re.S).strip()
    texte = re.sub(r"^[^<]*", "", texte)
    racine = ET.fromstring(texte)
    vues = []
    for vue in racine.findall("view"):
        # Le repère est donné par le plus grand élément de décor de la vue
        ref = None
        for e in vue:
            b = e.find("bounds")
            if e.tag in ("bezel", "overlay", "backdrop", "element") and b is not None:
                r = bornes(b)
                if ref is None or r[2] * r[3] > ref[2] * ref[3]:
                    ref = r
        ecrans = [bornes(s.find("bounds")) for s in vue.findall("screen") if s.find("bounds") is not None]
        if ref is None or not ecrans:
            continue
        # Plusieurs écrans (ninjaw...) : la vidéo couvre leur ensemble
        x = min(e[0] for e in ecrans)
        y = min(e[1] for e in ecrans)
        w = max(e[0] + e[2] for e in ecrans) - x
        h = max(e[1] + e[3] for e in ecrans) - y
        X, Y, W, H = ref
        vues.append((f"lay {vue.get('name')}", ((x - X + w / 2) / W, (y - Y + h / 2) / H, w / W, h / H)))
    return vues


def lire_cfgs(dossier):
    """nom de rom (minuscules) -> liste de (description, (cx, cy, w, h))"""
    cfgs = {}
    for chemin in glob.glob(os.path.join(dossier, "**", "config", "**", "*.cfg"), recursive=True):
        if "__MACOSX" in chemin:
            continue
        valeurs = dict(re.findall(r'^(\w+)\s*=\s*"?([^"\n]*)"?', open(chemin, errors="replace").read(), re.M))
        if "custom_viewport_width" not in valeurs:
            continue
        # Taille de l'overlay utilisé par ce cfg (2160x3840 si introuvable)
        W, H = 2160, 3840
        racine = chemin.split(os.sep + "config" + os.sep)[0]
        overlay = valeurs.get("input_overlay", "").lstrip(":").lstrip("\\")
        overlay_cfg = os.path.join(racine, overlay) if overlay else ""
        if overlay_cfg and os.path.isfile(overlay_cfg):
            m = re.search(r'overlay0_overlay\s*=\s*"?([^"\n]+)', open(overlay_cfg, errors="replace").read())
            png = os.path.join(os.path.dirname(overlay_cfg), m.group(1).strip()) if m else ""
            if png and os.path.isfile(png):
                W, H = Image.open(png).size
        try:
            x, y, w, h = [float(valeurs["custom_viewport_" + k]) for k in ("x", "y", "width", "height")]
        except (KeyError, ValueError):
            continue
        nom = os.path.splitext(os.path.basename(chemin))[0].lower()
        cfgs.setdefault(nom, []).append(("cfg RetroArch", ((x + w / 2) / W, (y + h / 2) / H, w / W, h / H)))
    return cfgs


def mesurer_trou(chemin):
    """Plus grande zone transparente du PNG : (cx, cy, w, h) ou None"""
    im = Image.open(chemin)
    if "A" not in im.getbands():
        return None
    masque = np.array(im.getchannel("A")) < 128
    etiquettes, n = ndimage.label(masque)
    if n == 0:
        return None
    k = int(np.argmax(ndimage.sum(masque, etiquettes, range(1, n + 1)))) + 1
    ys, xs = np.where(etiquettes == k)
    H, W = masque.shape
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    return ((x0 + x1) / 2 / W, (y0 + y1) / 2 / H, (x1 - x0) / W, (y1 - y0) / H)


def ecart(a, b):
    return max(abs(u - v) for u, v in zip(a, b))


def plus_proche(candidats, cible):
    return min(candidats, key=lambda c: ecart(c[1], cible))


# ---------------------------------------------------------------- choix

def choisir(lays, cfgs, trou):
    """Renvoie (source, géométrie, liste d'alertes) ou None"""
    alertes = []
    lay = cfg = None
    if lays:
        lay = plus_proche(lays, trou) if trou else lays[0]
    if cfgs:
        cfg = plus_proche(cfgs, trou) if trou else cfgs[0]

    if lay and cfg and ecart(lay[1], cfg[1]) > ACCORD:
        # Désaccord : on garde celle qui colle le mieux au PNG
        if trou:
            choix = lay if ecart(lay[1], trou) <= ecart(cfg[1], trou) else cfg
        else:
            choix = lay
        alertes.append(f"lay et cfg en desaccord ({ecart(lay[1], cfg[1]):.3f})")
    elif lay and cfg:
        choix = (lay[0] + " (= cfg)", lay[1])
        # Deux sources d'accord : un petit écart avec le PNG est normal
        # (vidéo au format du jeu, bords cachés sous le bezel, coins arrondis)
        if trou and ecart(choix[1], trou) <= TOLERANCE_ACCORD:
            return choix[0], choix[1], alertes
    else:
        choix = lay or cfg

    if choix is None:
        if trou is None:
            return None
        choix = ("zone transparente du PNG", trou)
        alertes.append("aucun lay ni cfg")
    elif trou is None:
        alertes.append("PNG sans zone transparente")
    elif ecart(choix[1], trou) > TOLERANCE:
        alertes.append(f"ecart avec le PNG {ecart(choix[1], trou):.3f}")
    return choix[0], choix[1], alertes


# ---------------------------------------------------------------- planches de contrôle

def planches(cas, prefixe):
    """Dessine chaque bezel avec la vidéo choisie (rouge) et la zone transparente (vert)"""
    os.makedirs(CONTROLE_DIR, exist_ok=True)
    L, Hc, par_page = 270, 480, 12
    for page in range(0, len(cas), par_page):
        lot = cas[page:page + par_page]
        planche = Image.new("RGB", (L * 6, (Hc + 40) * 2), (40, 40, 40))
        d = ImageDraw.Draw(planche)
        for i, (nom, chemin, geo, trou, texte) in enumerate(lot):
            im = Image.open(chemin).convert("RGBA").resize((L, Hc))
            fond = Image.new("RGBA", im.size, (255, 0, 255, 255))
            # Vidéo choisie en bleu sous le bezel, comme dans le thème
            dv = ImageDraw.Draw(fond)
            cx, cy, w, h = geo
            dv.rectangle([(cx - w / 2) * L, (cy - h / 2) * Hc, (cx + w / 2) * L, (cy + h / 2) * Hc], fill=(30, 90, 220, 255))
            fond.alpha_composite(im)
            dc = ImageDraw.Draw(fond)
            if trou:
                cx, cy, w, h = trou
                dc.rectangle([(cx - w / 2) * L, (cy - h / 2) * Hc, (cx + w / 2) * L, (cy + h / 2) * Hc], outline=(0, 255, 0, 255), width=2)
            cx, cy, w, h = geo
            dc.rectangle([(cx - w / 2) * L, (cy - h / 2) * Hc, (cx + w / 2) * L, (cy + h / 2) * Hc], outline=(255, 40, 40, 255), width=2)
            x0, y0 = (i % 6) * L, (i // 6) * (Hc + 40)
            planche.paste(fond.convert("RGB"), (x0, y0))
            d.text((x0 + 4, y0 + Hc + 4), nom, fill=(255, 255, 255))
            d.text((x0 + 4, y0 + Hc + 20), texte[:44], fill=(255, 200, 0))
        planche.save(os.path.join(CONTROLE_DIR, f"{prefixe}_{page // par_page + 1:02d}.png"))


# ---------------------------------------------------------------- principal

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--creer", action="store_true", help="crée les xml manquants (sinon mode test)")
    parser.add_argument("--lay", default=LAY_DIR)
    parser.add_argument("--cfg", default=CFG_DIR)
    parser.add_argument("--ajouter-reflet", nargs="*", metavar="JEU",
                        help="ajoute le reflet aux xml existants (tous si aucun nom donné) puis s'arrête")
    args = parser.parse_args()

    if args.ajouter_reflet is not None:
        noms = args.ajouter_reflet or [os.path.splitext(f)[0] for f in os.listdir(CONFIG_DIR) if f.lower().endswith(".xml")]
        faits = [n for n in noms if os.path.isfile(os.path.join(CONFIG_DIR, n + ".xml"))
                 and ajouter_reflet(os.path.join(CONFIG_DIR, n + ".xml"), os.path.join(BEZELS_DIR, n + ".png"))]
        print(f"reflet ajoute a {len(faits)} xml : {', '.join(faits)}")
        return 0

    print("Lecture des lay..."); lays = lire_lays(args.lay) if os.path.isdir(args.lay) else {}
    print("Lecture des cfg..."); cfgs = lire_cfgs(args.cfg) if os.path.isdir(args.cfg) else {}
    print(f"  {len(lays)} lay, {len(cfgs)} cfg")

    lignes, a_controler, crees, existants, ignores = [], [], [], [], []
    for fichier in sorted(os.listdir(BEZELS_DIR), key=str.lower):
        if not fichier.lower().endswith(".png"):
            continue
        nom = os.path.splitext(fichier)[0]
        chemin = os.path.join(BEZELS_DIR, fichier)
        cible = os.path.join(CONFIG_DIR, nom + ".xml")
        trou = mesurer_trou(chemin)
        res = choisir(lays.get(nom.lower(), []), cfgs.get(nom.lower(), []), trou)
        if os.path.exists(cible):
            existants.append(nom)
            continue
        if res is None:
            ignores.append(nom)
            continue
        source, geo, alertes = res
        px, py, sw, sh = (f"{v:.3f}" for v in geo)
        lignes.append(f"{nom:32} {source:40} pos {px} {py}  size {sw} {sh}  {'; '.join(alertes)}")
        if alertes:
            a_controler.append((nom, chemin, geo, trou, "; ".join(alertes)))
        if args.creer:
            # mode "x" : échoue plutôt que d'écraser un fichier
            with open(cible, "x", encoding="utf-8", newline="\r\n") as f:
                f.write(MODELE.format(source=source, px=px, py=py, sw=sw, sh=sh, reflet=bloc_reflet(geo, chemin)))
        crees.append(nom)

    with open(RAPPORT, "w", encoding="utf-8") as f:
        f.write(f"{'CREATION' if args.creer else 'MODE TEST (rien cree)'}\n")
        f.write(f"xml {'crees' if args.creer else 'a creer'} : {len(crees)}\n")
        f.write(f"xml deja presents (non touches) : {len(existants)} : {', '.join(existants)}\n")
        f.write(f"sans aucune source (a faire a la main) : {len(ignores)} : {', '.join(ignores)}\n")
        f.write(f"a controler : {len(a_controler)} (voir dossier controle)\n\n")
        f.write("=== A controler ===\n")
        f.writelines(l + "\n" for l in lignes if any(l.startswith(f"{c[0]:32}") for c in a_controler))
        f.write("\n=== Tous ===\n")
        f.writelines(l + "\n" for l in lignes)

    planches(a_controler, "a_controler")
    print(f"xml {'crees' if args.creer else 'a creer'} : {len(crees)}")
    print(f"deja presents (non touches) : {len(existants)}")
    print(f"sans source : {len(ignores)}")
    print(f"a controler : {len(a_controler)}")
    print(f"Rapport : {RAPPORT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
