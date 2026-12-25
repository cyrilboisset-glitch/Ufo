## Compresse les textures au chargement, avec la carte graphique : quatre fois moins de mémoire.
##
## Le jeu exporté ne sait pas compresser lui-même (outil réservé à l'éditeur). Ce calcul le remplace :
## BC7 (mode 6) pour les couleurs, BC5 pour les reliefs. En cas de souci, l'image reste telle quelle.
##
## Ne jamais charger ce fichier sur le web : RenderingDevice n'y existe pas. Passer par compression.gd.
extends RefCounted

const CODE := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, std430) readonly buffer Source { uint pixels[]; };
layout(set = 0, binding = 1, std430) writeonly buffer Sortie { uint blocs[]; };
layout(push_constant, std430) uniform Reglages { ivec2 taille; int debut; int sortie; int relief; int a; int b; int c; };

const int POIDS[16] = int[16](0, 4, 9, 13, 17, 21, 26, 30, 34, 38, 43, 47, 51, 55, 60, 64);

vec4 lire(ivec2 p) {
	p = min(p, taille - 1);
	return unpackUnorm4x8(pixels[debut + p.y * taille.x + p.x]) * 255.0;
}

uint mots[4];
void ecrire(inout int position, uint valeur, int bits) {
	int m = position >> 5, d = position & 31;
	mots[m] |= valeur << d;
	if (d + bits > 32) mots[m + 1] |= valeur >> (32 - d);
	position += bits;
}

// Extrémité sur 7 bits par canal plus un bit commun.
void arrondir(vec4 e, out ivec4 q, out int p) {
	float mieux = 1e20;
	for (int i = 0; i < 2; i++) {
		ivec4 t = clamp(ivec4(floor((e - float(i)) * 0.5 + 0.5)), 0, 127);
		vec4 d = vec4(t * 2 + i) - e;
		float erreur = dot(d, d);
		if (erreur < mieux) { mieux = erreur; q = t; p = i; }
	}
}

float indices(vec4 c[16], ivec4 q0, int p0, ivec4 q1, int p1, out int n[16]) {
	vec4 a = vec4(q0 * 2 + p0), b = vec4(q1 * 2 + p1);
	vec4 d = b - a;
	float l = max(dot(d, d), 1e-4), total = 0.0;
	for (int i = 0; i < 16; i++) {
		int k = clamp(int(dot(c[i] - a, d) / l * 15.0 + 0.5), 0, 15);
		float mieux = 1e20;
		for (int j = max(k - 1, 0); j <= min(k + 1, 15); j++) {
			vec4 v = floor((a * float(64 - POIDS[j]) + b * float(POIDS[j]) + 32.0) / 64.0) - c[i];
			float e = dot(v, v);
			if (e < mieux) { mieux = e; n[i] = j; }
		}
		total += mieux;
	}
	return total;
}

void couleur(vec4 c[16], int ou) {
	vec4 m = vec4(0.0);
	for (int i = 0; i < 16; i++) m += c[i];
	m /= 16.0;
	mat4 cov = mat4(0.0);
	for (int i = 0; i < 16; i++) { vec4 d = c[i] - m; cov += outerProduct(d, d); }
	vec4 axe = vec4(0.9, 1.0, 0.7, 0.8);
	for (int i = 0; i < 6; i++) { axe = cov * axe; float l = length(axe); axe = l > 1e-4 ? axe / l : vec4(0.5); }
	float bas = 1e9, haut = -1e9;
	for (int i = 0; i < 16; i++) { float t = dot(c[i] - m, axe); bas = min(bas, t); haut = max(haut, t); }
	vec4 e0 = clamp(m + axe * bas, 0.0, 255.0), e1 = clamp(m + axe * haut, 0.0, 255.0);
	ivec4 q0, q1, r0, r1; int p0, p1, s0, s1; int n[16], o[16];
	arrondir(e0, q0, p0); arrondir(e1, q1, p1);
	float erreur = indices(c, q0, p0, q1, p1, n);
	// Une passe de moindres carrés sur les extrémités.
	for (int tour = 0; tour < 2; tour++) {
		float aa = 0.0, ab = 0.0, bb = 0.0; vec4 ca = vec4(0.0), cb = vec4(0.0);
		for (int i = 0; i < 16; i++) {
			float w = float(POIDS[n[i]]) / 64.0, u = 1.0 - w;
			aa += u * u; ab += u * w; bb += w * w; ca += c[i] * u; cb += c[i] * w;
		}
		float det = aa * bb - ab * ab;
		if (abs(det) < 1e-3) break;
		arrondir(clamp((ca * bb - cb * ab) / det, 0.0, 255.0), r0, s0);
		arrondir(clamp((cb * aa - ca * ab) / det, 0.0, 255.0), r1, s1);
		float nouvelle = indices(c, r0, s0, r1, s1, o);
		if (nouvelle >= erreur) break;
		erreur = nouvelle; q0 = r0; q1 = r1; p0 = s0; p1 = s1; n = o;
	}
	// Le premier indice tient sur trois bits : il doit être petit.
	if (n[0] > 7) {
		ivec4 t = q0; q0 = q1; q1 = t; int u = p0; p0 = p1; p1 = u;
		for (int i = 0; i < 16; i++) n[i] = 15 - n[i];
	}
	int pos = 0;
	mots = uint[4](0u, 0u, 0u, 0u);
	ecrire(pos, 64u, 7);
	for (int k = 0; k < 4; k++) { ecrire(pos, uint(q0[k]), 7); ecrire(pos, uint(q1[k]), 7); }
	ecrire(pos, uint(p0), 1); ecrire(pos, uint(p1), 1);
	ecrire(pos, uint(n[0]), 3);
	for (int i = 1; i < 16; i++) ecrire(pos, uint(n[i]), 4);
	for (int k = 0; k < 4; k++) blocs[ou + k] = mots[k];
}

void canal(float v[16], int ou) {
	float bas = 255.0, haut = 0.0;
	for (int i = 0; i < 16; i++) { bas = min(bas, v[i]); haut = max(haut, v[i]); }
	mots = uint[4](0u, 0u, 0u, 0u);
	int pos = 0;
	ecrire(pos, uint(haut + 0.5), 8); ecrire(pos, uint(bas + 0.5), 8);
	for (int i = 0; i < 16; i++) {
		uint k = haut > bas ? uint(clamp((haut - v[i]) / (haut - bas) * 7.0 + 0.5, 0.0, 7.0)) : 0u;
		// 0 : haut, 1 : bas, 2 à 7 : entre les deux.
		ecrire(pos, k == 0u ? 0u : (k == 7u ? 1u : k + 1u), 3);
	}
	blocs[ou] = mots[0]; blocs[ou + 1] = mots[1];
}

void main() {
	ivec2 b_ = ivec2(gl_GlobalInvocationID.xy);
	ivec2 grille = (taille + 3) / 4;
	if (b_.x >= grille.x || b_.y >= grille.y) return;
	int ou = sortie + (b_.y * grille.x + b_.x) * 4;
	vec4 c[16];
	for (int i = 0; i < 16; i++) c[i] = lire(b_ * 4 + ivec2(i & 3, i >> 2));
	if (relief == 0) { couleur(c, ou); return; }
	float v[16];
	for (int i = 0; i < 16; i++) v[i] = c[i].r;
	canal(v, ou);
	for (int i = 0; i < 16; i++) v[i] = c[i].g;
	canal(v, ou + 2);
}
"""

static var _rd: RenderingDevice
static var _nuanceur: RID
static var _tuyau: RID
static var forcer := false # pour les essais sans carte graphique
static var _pret := 0 # 0 : pas essayé, 1 : prêt, -1 : impossible


static func possible() -> bool:
	if _pret == 0:
		_pret = -1
		# Un rendu sans carte graphique décode ces formats trop lentement.
		if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU and not forcer:
			return false
		var principal := RenderingServer.get_rendering_device()
		if principal == null or not principal.texture_is_format_supported_for_usage(
				RenderingDevice.DATA_FORMAT_BC7_UNORM_BLOCK, RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT):
			return false
		_rd = RenderingServer.create_local_rendering_device()
		if _rd == null:
			return false
		var source := RDShaderSource.new()
		source.source_compute = CODE
		var spirv := _rd.shader_compile_spirv_from_source(source)
		if spirv.compile_error_compute != "":
			push_warning("Compression des textures : " + spirv.compile_error_compute)
			return false
		_nuanceur = _rd.shader_create_from_spirv(spirv)
		_tuyau = _rd.compute_pipeline_create(_nuanceur)
		if _tuyau.is_valid():
			_pret = 1
	return _pret == 1


## Image avec ses niveaux réduits → même image compressée (ou l'originale si c'est impossible).
static func compresser(image: Image, relief: bool) -> Image:
	var l := image.get_width()
	var h := image.get_height()
	if l < 64 or l % 4 != 0 or h % 4 != 0 or image.is_compressed() or not image.has_mipmaps() or not possible():
		return image
	var brute := image
	if image.get_format() != Image.FORMAT_RGBA8:
		brute = image.duplicate()
		brute.convert(Image.FORMAT_RGBA8)
	var donnees := brute.get_data()
	var entree := _rd.storage_buffer_create(donnees.size(), donnees)
	var niveaux: Array[PackedInt32Array] = []
	var debut := 0
	var total := 0
	while true:
		niveaux.append(PackedInt32Array([l, h, debut, total, 1 if relief else 0, 0, 0, 0]))
		debut += l * h
		total += ((l + 3) / 4) * ((h + 3) / 4) * 4
		if l == 1 and h == 1:
			break
		l = maxi(1, l / 2)
		h = maxi(1, h / 2)
	var sortie := _rd.storage_buffer_create(total * 4)
	var liens: Array[RDUniform] = []
	for i in 2:
		var u := RDUniform.new()
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		u.binding = i
		u.add_id([entree, sortie][i])
		liens.append(u)
	var ensemble := _rd.uniform_set_create(liens, _nuanceur, 0)
	var liste := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(liste, _tuyau)
	_rd.compute_list_bind_uniform_set(liste, ensemble, 0)
	for n in niveaux:
		var octets := n.to_byte_array()
		_rd.compute_list_set_push_constant(liste, octets, octets.size())
		_rd.compute_list_dispatch(liste, ceili(n[0] / 32.0), ceili(n[1] / 32.0), 1)
	_rd.compute_list_end()
	_rd.submit()
	_rd.sync()
	var resultat := _rd.buffer_get_data(sortie)
	for r: RID in [ensemble, entree, sortie]:
		_rd.free_rid(r)
	if resultat.size() != total * 4:
		return image
	return Image.create_from_data(image.get_width(), image.get_height(), true,
			Image.FORMAT_RGTC_RG if relief else Image.FORMAT_BPTC_RGBA, resultat)


## À appeler en quittant.
static func fermer() -> void:
	if _rd != null:
		if _tuyau.is_valid():
			_rd.free_rid(_tuyau)
		if _nuanceur.is_valid():
			_rd.free_rid(_nuanceur)
		_rd.free()
		_rd = null
	_pret = 0
