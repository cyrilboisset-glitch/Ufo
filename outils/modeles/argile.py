"""Argile : sculpture par champ de distance.

Chaque muscle, plaque ou creux est une forme fondue dans la masse, comme on ajoute ou retire de la
glaise. La surface est ensuite extraite très finement, bosselée, puis peinte sommet par sommet.
Coordonnées du jeu : x à droite, y en haut, -z devant, en mètres.
"""
import math

import numpy as np
from numba import njit, prange

# Canaux de matière : chitine, os, lueur, nuance libre.
PEAU, CHITINE, OS, LUEUR = (0.0, 0.0, 0.0, 0.5), (1.0, 0.0, 0.0, 0.5), (0.0, 1.0, 0.0, 0.5), (0.0, 0.0, 1.0, 0.5)
UNION, CREUSE, SILLON, BOSSE, PEINDRE = range(5)


@njit(inline="always")
def _lisse(a, b, x):
    t = (x - a) / (b - a)
    t = 0.0 if t < 0.0 else (1.0 if t > 1.0 else t)
    return t * t * (3.0 - 2.0 * t)


@njit(inline="always")
def _poser(d, c, i, j, k, n, r, fondu, op, mat, canal, val):
    """Fond une distance n dans le champ."""
    a = d[i, j, k]
    if op == 0:
        h = max(fondu - abs(a - n), 0.0) / fondu
        d[i, j, k] = min(a, n) - h * h * fondu * 0.25
        w = 0.5 + 0.5 * (a - n) / fondu
        if w > 0.0:
            w = min(w, 1.0)
            for q in range(4):
                c[i, j, k, q] += (mat[q] - c[i, j, k, q]) * w
    elif op == 1:
        n = -n
        h = max(fondu - abs(a - n), 0.0) / fondu
        d[i, j, k] = max(a, n) + h * h * fondu * 0.25
        w = 0.5 + 0.5 * (n - a) / fondu
        if w > 0.0 and canal >= 0:
            c[i, j, k, canal] += (val - c[i, j, k, canal]) * min(w, 1.0)
    elif abs(a) < 0.09:
        e = (n + r) / r  # 0 au cœur, 1 au bord
        if e < 2.6:
            g = math.exp(-e * e * 1.6)
            if op == 2:
                d[i, j, k] = a + fondu * g
            elif op == 3:
                d[i, j, k] = a - fondu * g
            if canal >= 0:
                w = 1.0 - _lisse(0.55, 1.05, e)
                c[i, j, k, canal] += (val - c[i, j, k, canal]) * w


@njit(parallel=True, fastmath=True)
def _tube(d, c, o, h, P, R, U, apl, fondu, op, mat, canal, val):
    n = len(P)
    m = R.max() * max(1.0, apl) * (2.8 if op >= 2 else 1.0) + fondu + 2 * h + (0.045 if op == 0 else 0.0)
    b0 = np.zeros(3, np.int64)
    b1 = np.zeros(3, np.int64)
    for a in range(3):
        b0[a] = max(0, int((P[:, a].min() - m - o[a]) / h))
        b1[a] = min(d.shape[a], int((P[:, a].max() + m - o[a]) / h) + 2)
    k_ = min(1.0, apl)
    for i in prange(b0[0], b1[0]):
        x = o[0] + i * h
        for j in range(b0[1], b1[1]):
            y = o[1] + j * h
            for k in range(b0[2], b1[2]):
                z = o[2] + k * h
                mieux = 1e9
                rr = 0.01
                for s in range(n - 1):
                    ax, ay, az = P[s, 0], P[s, 1], P[s, 2]
                    bx, by, bz = P[s + 1, 0] - ax, P[s + 1, 1] - ay, P[s + 1, 2] - az
                    l2 = bx * bx + by * by + bz * bz + 1e-12
                    t = ((x - ax) * bx + (y - ay) * by + (z - az) * bz) / l2
                    t = 0.0 if t < 0.0 else (1.0 if t > 1.0 else t)
                    qx, qy, qz = x - ax - bx * t, y - ay - by * t, z - az - bz * t
                    if apl != 1.0:
                        u = qx * U[s, 0] + qy * U[s, 1] + qz * U[s, 2]
                        g = u / apl - u
                        qx += U[s, 0] * g
                        qy += U[s, 1] * g
                        qz += U[s, 2] * g
                    r = R[s] + (R[s + 1] - R[s]) * t
                    e = (math.sqrt(qx * qx + qy * qy + qz * qz) - r) * k_
                    if e < mieux:
                        mieux = e
                        rr = r * k_
                if op >= 2 or mieux < d[i, j, k] + fondu or op == 1:
                    _poser(d, c, i, j, k, mieux, rr, fondu, op, mat, canal, val)


@njit(parallel=True, fastmath=True)
def _oeuf(d, c, o, h, C, M, r, fondu, op, mat, canal, val):
    """Ellipsoïde ; M : axes en lignes."""
    m = r.max() * (2.8 if op >= 2 else 1.0) + fondu + 2 * h + (0.045 if op == 0 else 0.0)
    b0 = np.zeros(3, np.int64)
    b1 = np.zeros(3, np.int64)
    for a in range(3):
        b0[a] = max(0, int((C[a] - m - o[a]) / h))
        b1[a] = min(d.shape[a], int((C[a] + m - o[a]) / h) + 2)
    rm = r.min()
    for i in prange(b0[0], b1[0]):
        x = o[0] + i * h - C[0]
        for j in range(b0[1], b1[1]):
            y = o[1] + j * h - C[1]
            for k in range(b0[2], b1[2]):
                z = o[2] + k * h - C[2]
                u = (M[0, 0] * x + M[0, 1] * y + M[0, 2] * z) / r[0]
                v = (M[1, 0] * x + M[1, 1] * y + M[1, 2] * z) / r[1]
                w = (M[2, 0] * x + M[2, 1] * y + M[2, 2] * z) / r[2]
                k0 = math.sqrt(u * u + v * v + w * w)
                k1 = math.sqrt((u / r[0]) ** 2 + (v / r[1]) ** 2 + (w / r[2]) ** 2) + 1e-9
                e = k0 * (k0 - 1.0) / k1 if k0 > 1e-6 else -rm
                e = max(e, -rm)
                if op >= 2 or e < d[i, j, k] + fondu or op == 1:
                    _poser(d, c, i, j, k, e, rm, fondu, op, mat, canal, val)


@njit(parallel=True, fastmath=True)
def _lamelles(d, c, o, h, P, D, L, ang, portee, nombre, ep, bas, feston, fin, joint):
    """Plaques qui se chevauchent le long d'un axe, moulées sur la masse."""
    n = len(P)
    b0 = np.zeros(3, np.int64)
    b1 = np.zeros(3, np.int64)
    m = portee.max() + 0.03
    for a in range(3):
        b0[a] = max(0, int((P[:, a].min() - m - o[a]) / h))
        b1[a] = min(d.shape[a], int((P[:, a].max() + m - o[a]) / h) + 2)
    for i in prange(b0[0], b1[0]):
        x = o[0] + i * h
        for j in range(b0[1], b1[1]):
            y = o[1] + j * h
            for k in range(b0[2], b1[2]):
                a0 = d[i, j, k]
                if abs(a0) > max(0.07, ep + 0.025):
                    continue
                z = o[2] + k * h
                mieux = 1e9
                tt = 0.0
                qx = qy = qz = 0.0
                sm = 0
                tm = 0.0
                somme = 0.0
                poids = 0.0
                for s in range(n - 1):
                    ax, ay, az = P[s, 0], P[s, 1], P[s, 2]
                    bx, by, bz = P[s + 1, 0] - ax, P[s + 1, 1] - ay, P[s + 1, 2] - az
                    l2 = bx * bx + by * by + bz * bz + 1e-12
                    t0 = ((x - ax) * bx + (y - ay) * by + (z - az) * bz) / l2
                    t = 0.0 if t0 < 0.0 else (1.0 if t0 > 1.0 else t0)
                    vx, vy, vz = x - ax - bx * t, y - ay - by * t, z - az - bz * t
                    e = vx * vx + vy * vy + vz * vz
                    # Avancement moyen des segments proches : sans lui, chaque coude de l'axe marque la coque.
                    q_ = math.exp(-e / (0.05 * (portee[s] + 1e-6) ** 2))
                    somme += q_ * (L[s] + (L[s + 1] - L[s]) * t)
                    poids += q_
                    if e < mieux:
                        mieux = e
                        qx, qy, qz = vx, vy, vz
                        sm = s
                        tm = t
                        tt = L[s] + (L[s + 1] - L[s]) * t
                        if (s == 0 and t0 < 0.0) or (s == n - 2 and t0 > 1.0):
                            tt = -1.0
                if tt < 0.0:
                    continue
                r = math.sqrt(mieux) + 1e-9
                lim_r = portee[sm] + (portee[sm + 1] - portee[sm]) * tm
                if r > lim_r:
                    continue
                dx = D[sm, 0] + (D[sm + 1, 0] - D[sm, 0]) * tm
                dy = D[sm, 1] + (D[sm + 1, 1] - D[sm, 1]) * tm
                dz = D[sm, 2] + (D[sm + 1, 2] - D[sm, 2]) * tm
                co = (qx * dx + qy * dy + qz * dz) / r / math.sqrt(dx * dx + dy * dy + dz * dz)
                an = math.acos(max(-1.0, min(1.0, co)))
                # Le bord avance en pointe vers le milieu de chaque plaque.
                courbe = feston * (an / 1.6) ** 2 / nombre * 1.2
                u = ((somme / poids if poids > 1e-30 else tt) + courbe) * nombre
                num = math.floor(u)
                s_ = u - num
                lim = ang[sm] + (ang[sm + 1] - ang[sm]) * tm
                lim *= 1.0 - 0.16 * (1.0 - math.sin(math.pi * min(1.0, s_ * 1.05)))
                w = _lisse(lim, lim - 0.10, an)
                w *= _lisse(0.0, fin, tt) * _lisse(1.0, 1.0 - fin, tt)
                if w <= 0.0:
                    continue
                prof = bas + (1.0 - bas) * s_ ** 1.25
                if s_ < 0.07:
                    prof = 1.0 + (prof - 1.0) * _lisse(0.0, 0.07, s_)
                d[i, j, k] = a0 - ep * prof * w
                c[i, j, k, 0] = max(c[i, j, k, 0], w)
                c[i, j, k, 1] *= 1.0 - w
                # Sous le bord de la plaque voisine, la chair luit.
                c[i, j, k, 2] = max(c[i, j, k, 2] * (1.0 - w), joint * w * _lisse(0.20, 0.07, s_) * (1.0 if num > 0 else 0.0))
                c[i, j, k, 3] += (s_ - c[i, j, k, 3]) * w


@njit(parallel=True)
def _coller(d, o, h, p, portee):
    """Point de la surface le plus proche de chaque point."""
    r = p.copy()
    m = int(portee / h)
    for q in prange(len(p)):
        c = ((p[q] - o) / h)
        i0, j0, k0 = int(c[0]), int(c[1]), int(c[2])
        mieux = 1e18
        for i in range(max(0, i0 - m), min(d.shape[0], i0 + m)):
            for j in range(max(0, j0 - m), min(d.shape[1], j0 + m)):
                for k in range(max(0, k0 - m), min(d.shape[2], k0 + m)):
                    if abs(d[i, j, k]) < h * 0.75:
                        e = (i - c[0]) ** 2 + (j - c[1]) ** 2 + (k - c[2]) ** 2
                        if e < mieux:
                            mieux = e
                            r[q, 0], r[q, 1], r[q, 2] = o[0] + i * h, o[1] + j * h, o[2] + k * h
    return r


# --- Bruits --------------------------------------------------------------------------------------

@njit(inline="always")
def _h(i, j, k):
    n = (i * 374761393 + j * 668265263 + k * 1274126177) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return (n ^ (n >> 16)) & 0xFFFFFFFF


@njit(inline="always")
def _grad(q, x, y, z):
    q &= 15
    u = x if q < 8 else y
    v = y if q < 4 else (x if q == 12 or q == 14 else z)
    return (u if q & 1 == 0 else -u) + (v if q & 2 == 0 else -v)


@njit
def bruit(x, y, z):
    i, j, k = int(math.floor(x)), int(math.floor(y)), int(math.floor(z))
    x, y, z = x - i, y - j, z - k
    u, v, w = x * x * x * (x * (x * 6 - 15) + 10), y * y * y * (y * (y * 6 - 15) + 10), z * z * z * (z * (z * 6 - 15) + 10)
    r = 0.0
    for a in range(2):
        for b in range(2):
            for e in range(2):
                g = _grad(_h(i + a, j + b, k + e), x - a, y - b, z - e)
                r += g * (u if a else 1 - u) * (v if b else 1 - v) * (w if e else 1 - w)
    return r


@njit
def fbm(x, y, z, octaves=4):
    r, a, t = 0.0, 0.5, 0.0
    for _ in range(octaves):
        r += a * bruit(x, y, z)
        t += a
        x, y, z, a = x * 2.03 + 1.7, y * 2.03 + 9.2, z * 2.03 + 3.1, a * 0.5
    return r / t


@njit
def cellules(x, y, z):
    """Distances aux deux germes les plus proches et numéro du premier."""
    i, j, k = int(math.floor(x)), int(math.floor(y)), int(math.floor(z))
    a, b, num = 9.0, 9.0, 0
    for u in range(i - 1, i + 2):
        for v in range(j - 1, j + 2):
            for w in range(k - 1, k + 2):
                q = _h(u, v, w)
                px, py, pz = u + (q & 1023) / 1023.0, v + ((q >> 10) & 1023) / 1023.0, w + ((q >> 20) & 1023) / 1023.0
                e = math.sqrt((px - x) ** 2 + (py - y) ** 2 + (pz - z) ** 2)
                if e < a:
                    a, b, num = e, a, q
                elif e < b:
                    b = e
    return a, b, num


@njit(parallel=True)
def _bosseler(p, n, u, c, dehors, force, fibre, ecaille):
    """Fibres et plis sur la peau, stries de croissance sur la chitine."""
    r = np.empty_like(p)
    for i in prange(len(p)):
        x, y, z = p[i]
        le = x * u[i, 0] + y * u[i, 1] + z * u[i, 2]
        a, b, e = x - u[i, 0] * le, y - u[i, 1] * le, z - u[i, 2] * le
        s = fibre * 0.16 - fibre
        fib = 1.0 - abs(bruit(x * fibre + u[i, 0] * le * s, y * fibre + u[i, 1] * le * s, z * fibre + u[i, 2] * le * s)) * 2.4
        pli = 1.0 - abs(bruit(a * 11 + u[i, 0] * le * 42, b * 11 + u[i, 1] * le * 42, e * 11 + u[i, 2] * le * 42)) * 2.0
        f1, f2, _ = cellules(x * ecaille, y * ecaille, z * ecaille)
        ec = min((f2 - f1) * 2.4, 1.0) - 0.6
        gros = fbm(x * 9, y * 9, z * 9, 3)
        chit, os_, lum = c[i, 0], c[i, 1], c[i, 2]
        dos = dehors[i]
        peau = fib * 0.55 + pli * 0.30 + ec * (0.20 + 0.55 * dos) + gros * 0.6
        q = bruit(x * 34, y * 34, z * 34)
        droit = 1.0 - (n[i, 0] * u[i, 0] + n[i, 1] * u[i, 1] + n[i, 2] * u[i, 2]) ** 2
        strie = -abs(bruit(a * 20 + u[i, 0] * le * 95 + q * 0.6, b * 20 + u[i, 1] * le * 95, e * 20 + u[i, 2] * le * 95)) * 1.1 * droit ** 2 + q * 0.35 + gros * 0.7
        os2 = -abs(bruit(x * 60 + u[i, 0] * le * -50, y * 60 + u[i, 1] * le * -50, z * 60 + u[i, 2] * le * -50)) * 0.6
        k = force * ((1 - chit) * (1 - os_) * peau + chit * strie * 0.62 + os_ * os2 * 0.5) * (1 - lum)
        for q_ in range(3):
            r[i, q_] = p[i, q_] + n[i, q_] * k
    return r


@njit(parallel=True)
def _peindre(p, n, u, c, cav, pal, motif, force, frequence, haut):
    """Couleur, rugosité et lueur de chaque sommet. pal : dos, flanc, ventre, motif, chitine, arête, os, lueur, extrémités, chair vive."""
    coul = np.empty((len(p), 3), np.float32)
    etat = np.empty((len(p), 3), np.float32)
    for i in prange(len(p)):
        x, y, z = p[i]
        chit, os_, lum, ton = c[i]
        # Ombre inversée : dos sombre, ventre clair, comme les bêtes sauvages.
        dos = _lisse(-0.55, 0.75, n[i, 2] * 0.62 + n[i, 1] * 0.58 + fbm(x * 5, y * 5, z * 5, 3) * 0.55)
        ventre = _lisse(0.15, 0.95, -n[i, 2] * 0.85 - n[i, 1] * 0.35 + fbm(x * 7 + 4, y * 7, z * 7, 3) * 0.6) * (1 - dos)
        g = fbm(x * 13, y * 13 + 7, z * 13, 5)
        fin = fbm(x * 48, y * 48, z * 48 + 3, 3)
        k = np.empty(3)
        for q in range(3):
            v = pal[1, q] + (pal[0, q] - pal[1, q]) * dos
            k[q] = v + (pal[2, q] - v) * ventre
        # Motif de l'espèce, surtout sur le dos et l'extérieur.
        le = x * u[i, 0] + y * u[i, 1] + z * u[i, 2]
        m = 0.0
        if motif == 1:  # rayures fondues, en travers des membres
            m = _lisse(0.05, 0.55, math.sin(le * frequence + fbm(x * 7, y * 7, z * 7, 3) * 7.0 + (y if abs(u[i, 1]) < 0.5 else 0.0) * frequence * 0.5))
        elif motif == 2:  # taches cernées
            f1, f2, num = cellules(x * frequence + g, y * frequence, z * frequence)
            m = _lisse(0.52, 0.40, f1) * (0.4 + 0.6 * ((num >> 5) & 7) / 7.0)
        elif motif == 3:  # craquelures larges
            f1, f2, _ = cellules(x * frequence + g * 0.8, y * frequence + fin * 0.2, z * frequence)
            m = _lisse(0.16, 0.03, f2 - f1)
        elif motif == 4:  # nuages
            m = _lisse(0.02, 0.24, fbm(x * frequence, y * frequence, z * frequence, 5))
        m *= force * (0.25 + 0.75 * dos)
        for q in range(3):
            k[q] += (pal[3, q] - k[q]) * m
            k[q] *= 1.0 + g * 0.75 + fin * 0.35
        # Mains, pieds et bouts plus foncés.
        b = _lisse(0.30, 0.02, y) * haut
        for q in range(3):
            k[q] += (pal[8, q] - k[q]) * b * 0.8
        # Vaisseaux sous la peau fine du ventre.
        va = 1.0 - _lisse(0.0, 0.045, abs(bruit(x * 19 + g * 1.5, y * 19, z * 19)))
        for q in range(3):
            k[q] += (pal[9, q] - k[q]) * va * (0.12 + 0.38 * ventre)
        rug = 0.50 - 0.16 * _lisse(-0.05, 0.25, fbm(x * 8 + 11, y * 8, z * 8, 4)) + fin * 0.12
        # Chitine : sombre à la base, teintée vers la tranche, arêtes polies.
        cc = np.empty(3)
        t = _lisse(0.45, 1.0, ton + g * 0.25)
        for q in range(3):
            cc[q] = pal[4, q] * (0.8 + g * 0.9 + fin * 0.4) + (pal[5, q] - pal[4, q]) * t * 0.55
        rc = 0.27 + fin * 0.14 - 0.06 * t
        ko = np.empty(3)
        for q in range(3):
            ko[q] = pal[6, q] * (0.72 + 0.28 * _lisse(-0.2, 0.3, g) + fin * 0.3)
        cr, vif = cav[i, 0], cav[i, 1]
        for q in range(3):
            k[q] = k[q] * (1.0 - 0.80 * cr) + pal[1, q] * 1.1 * vif * 0.35
            cc[q] = cc[q] * (1.0 - 0.86 * cr) + (pal[5, q] * 1.5 - cc[q]) * vif * 0.8
            ko[q] = ko[q] * (1.0 - 0.75 * cr)
            a = k[q] + (cc[q] - k[q]) * chit
            a += (ko[q] - a) * os_
            # Autour d'une lueur, la chair est à vif.
            a += (pal[9, q] - a) * _lisse(0.02, 0.35, lum) * 0.6
            a += (pal[7, q] - a) * _lisse(0.35, 0.8, lum)
            coul[i, q] = min(max(a, 0.0), 1.0)
        r = rug + (rc - rug) * chit
        r += (0.42 - r) * os_ + cr * 0.18 - vif * 0.08
        etat[i, 0] = min(max(r, 0.08), 1.0)
        etat[i, 1] = lum
        etat[i, 2] = chit
    return coul, etat


@njit(parallel=True)
def _axes(p, A, B):
    """Direction de l'os le plus proche de chaque sommet."""
    r = np.empty_like(p)
    for i in prange(len(p)):
        mieux = 1e9
        for s in range(len(A)):
            b = B[s] - A[s]
            l2 = (b * b).sum() + 1e-12
            t = ((p[i] - A[s]) * b).sum() / l2
            t = min(max(t, 0.0), 1.0)
            e = ((p[i] - A[s] - b * t) ** 2).sum()
            if e < mieux:
                mieux = e
                r[i] = b / math.sqrt(l2)
    return r


@njit
def _moyenne(v, f, tours):
    """Lissage d'un champ par sommet, de proche en proche."""
    for _ in range(tours):
        s = v.copy()
        n = np.ones(len(v))
        for t in f:
            for a in range(3):
                i, j = t[a], t[(a + 1) % 3]
                s[i] += v[j]
                s[j] += v[i]
                n[i] += 1
                n[j] += 1
        for i in range(len(v)):
            v[i] = s[i] / n[i]
    return v


def courbe(points, n=7):
    """Courbe lisse passant par les points (n intervalles entre deux points)."""
    p = [np.asarray(q, float) for q in points]
    if n == 1:
        return np.array(p)
    if len(p) == 2:
        return np.array([p[0] + (p[1] - p[0]) * i / 3 for i in range(4)])
    p = [p[0] * 2 - p[1]] + p + [p[-1] * 2 - p[-2]]
    r = []
    for i in range(1, len(p) - 2):
        a, b, c, d = p[i - 1:i + 3]
        for k in range(n):
            t = k / n
            r.append(0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    r.append(p[-2])
    return np.array(r)


def _suite(valeurs, n):
    v = np.atleast_1d(np.asarray(valeurs, float))
    if v.ndim > 1:
        return np.stack([_suite(v[:, a], n) for a in range(v.shape[1])], axis=1)
    return np.interp(np.linspace(0, 1, n), np.linspace(0, 1, len(v)), v) if len(v) > 1 else np.full(n, v[0])


def norme(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-9)


class Argile:
    def __init__(self, mini, maxi, pas=0.0035):
        self.o = np.array(mini, float)
        self.pas = pas
        t = np.ceil((np.array(maxi, float) - self.o) / pas).astype(int) + 1
        self.d = np.full(t, 0.5, np.float32)
        self.c = np.zeros((*t, 4), np.float32)
        self.c[..., 3] = 0.5

    def _cotes(self, sym):
        return ((1.0, 1.0, 1.0), (-1.0, 1.0, 1.0)) if sym else ((1.0, 1.0, 1.0),)

    def tube(self, points, rayons, mat=PEAU, fondu=0.02, aplat=1.0, travers=None, op=UNION, canal=-1, val=1.0, sym=True, n=7):
        """Boudin le long d'une courbe. aplat : épaisseur relative dans la direction « travers »."""
        p = courbe(points, n)
        r = _suite(rayons, len(p))
        u = np.tile(norme(travers if travers is not None else (1, 0, 0)), (len(p), 1))
        tg = np.gradient(p, axis=0)
        tg /= np.linalg.norm(tg, axis=1, keepdims=True) + 1e-12
        u = u - tg * (u * tg).sum(axis=1, keepdims=True)
        u /= np.linalg.norm(u, axis=1, keepdims=True) + 1e-12
        for s in self._cotes(sym):
            _tube(self.d, self.c, self.o, self.pas, p * s, r, u * s, float(aplat), float(max(fondu, 1e-4)), op, np.array(mat, float), canal, float(val))
        return p

    def muscle(self, a, b, r, creux=(0, 0, 0), profil=(0.35, 0.8, 1.0, 0.8, 0.32), **k):
        """Fuseau entre deux attaches ; creux : décalage du ventre du muscle."""
        a, b = np.asarray(a, float), np.asarray(b, float)
        return self.tube([a, (a + b) / 2 + np.asarray(creux, float), b], [r * q for q in profil], **k)

    def oeuf(self, centre, rayons, mat=PEAU, fondu=0.03, axe=None, travers=None, op=UNION, canal=-1, val=1.0, sym=True):
        """Ellipsoïde ; axe : direction de son deuxième rayon."""
        y = norme(axe if axe is not None else (0, 1, 0))
        x = np.asarray(travers if travers is not None else (1, 0, 0), float)
        x = norme(x - y * (x @ y))
        m = np.stack([x, y, np.cross(x, y)])
        r = np.array([rayons] * 3 if np.isscalar(rayons) else rayons, float)
        for s in self._cotes(sym):
            _oeuf(self.d, self.c, self.o, self.pas, np.asarray(centre, float) * s, m * s, r, float(max(fondu, 1e-4)), op, np.array(mat, float), canal, float(val))

    def creuser(self, centre, rayons, fondu=0.012, canal=-1, val=1.0, **k):
        self.oeuf(centre, rayons, fondu=fondu, op=CREUSE, canal=canal, val=val, **k)

    def sillon(self, points, rayon, profondeur, canal=-1, val=1.0, **k):
        self.tube(points, rayon, fondu=profondeur, op=SILLON, canal=canal, val=val, **k)

    def cordon(self, points, rayon, hauteur, canal=-1, val=1.0, **k):
        self.tube(points, rayon, fondu=hauteur, op=BOSSE, canal=canal, val=val, **k)

    def coller(self, points, n=7, portee=0.11):
        """Courbe ramenée sur la surface."""
        p = _coller(self.d, self.o, self.pas, courbe(points, n), portee)
        for _ in range(2):
            p[1:-1] = (p[:-2] + p[1:-1] * 2 + p[2:]) / 4
        return p

    def lueur(self, points, rayon, profondeur=0.004, val=1.0, n=7, **k):
        """Fente lumineuse creusée dans la surface."""
        self.sillon(self.coller(points, n), rayon, profondeur, canal=2, val=val, n=1, **k)

    def lamelles(self, points, dehors, angle, portee, nombre, epaisseur, bas=0.25, feston=0.8, fin=0.03, joint=0.0, sym=True, n=7):
        """Carapace en plaques chevauchées le long d'un axe ; angle : demi-ouverture en degrés."""
        p = courbe(points, n)
        l = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
        d = np.asarray(dehors, float)
        d = _suite(d, len(p)) if d.ndim > 1 else np.tile(d, (len(p), 1))
        tg = np.gradient(p, axis=0)
        tg /= np.linalg.norm(tg, axis=1, keepdims=True) + 1e-12
        d = d - tg * (d * tg).sum(axis=1, keepdims=True)
        d /= np.linalg.norm(d, axis=1, keepdims=True) + 1e-12
        if sym and np.abs(p[:, 0]).max() < 1e-6 and np.abs(d[:, 0]).max() < 1e-6:
            sym, epaisseur = False, epaisseur * 2  # rangée centrale : un seul passage
        for s in self._cotes(sym):
            _lamelles(self.d, self.c, self.o, self.pas, p * s, d * s, l / l[-1], np.radians(_suite(angle, len(p))), _suite(portee, len(p)), float(nombre),
                      float(epaisseur), float(bas), float(feston), float(fin), float(joint))

    def extraire(self, os_, palette, motif=0, force=0.7, frequence=40.0, relief=0.0035, fibre=26.0, ecaille=70.0, pieds=1.0):
        """Surface finale : sommets, faces, couleurs et état (rugosité, lueur, chitine)."""
        from scipy import ndimage
        from skimage import measure
        v, f, _, _ = measure.marching_cubes(self.d, 0.0)
        # Petits morceaux détachés : retirés.
        etiq = self._morceaux(len(v), f)
        compte = np.bincount(etiq)
        garde = compte[etiq] > 400
        if not garde.all():
            neuf = np.cumsum(garde) - 1
            f = neuf[f[garde[f].all(axis=1)]]
            v = v[garde]
        c = np.stack([ndimage.map_coordinates(self.c[..., q], v.T, order=1, mode="nearest") for q in range(4)], axis=1).astype(float)
        c = np.clip(c, 0, 1)
        p = v.astype(float) * self.pas + self.o
        f = f[:, ::-1].copy()
        n = self._normales(p, f)
        if (n * (p - p.mean(axis=0))).sum() < 0:
            f = f[:, ::-1].copy()
            n = -n
        A = np.array([a for a, b in os_], float)
        B = np.array([b for a, b in os_], float)
        u = _axes(p, A, B)
        dehors = np.clip(0.5 + 0.6 * n[:, 2] + 0.3 * n[:, 1], 0, 1)
        p = _bosseler(p, n, u, c, dehors, relief, fibre, ecaille)
        n = self._normales(p, f)
        # Creux et arêtes : écart entre la surface et sa version lissée, à deux échelles.
        cav = np.zeros(len(p))
        vif = np.zeros(len(p))
        for tours, k in ((6, 1.0), (40, 0.55)):
            m = np.stack([_moyenne(p[:, a].copy(), f, tours) for a in range(3)], axis=1)
            e = ((p - m) * n).sum(axis=1) / (self.pas * math.sqrt(tours) * 0.55)
            cav = np.maximum(cav, np.clip(-e * 1.5 * k - 0.05, 0, 1))
            vif = np.maximum(vif, np.clip(e * 1.5 * k - 0.12, 0, 1))
        coul, etat = _peindre(p, n, u, c, np.stack([cav, vif], axis=1), np.array(palette, float), motif, force, frequence, pieds)
        self.v, self.f, self.n = p, f, n
        return p, f, coul, etat

    @staticmethod
    def _morceaux(n, f):
        from scipy.sparse import coo_matrix
        from scipy.sparse.csgraph import connected_components
        i = np.concatenate([f[:, 0], f[:, 1]])
        j = np.concatenate([f[:, 1], f[:, 2]])
        return connected_components(coo_matrix((np.ones(len(i), np.int8), (i, j)), shape=(n, n)), directed=False)[1]

    @staticmethod
    def _normales(p, f):
        a = np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]])
        n = np.stack([np.bincount(f.ravel(), np.repeat(a[:, q], 3), len(p)) for q in range(3)], axis=1)
        return n / (np.linalg.norm(n, axis=1, keepdims=True) + 1e-12)
