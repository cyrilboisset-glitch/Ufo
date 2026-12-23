## Calculs et rapport du diagnostic. Aucun affichage : testable sans fenêtre.
extends RefCounted


## Images/s moyennes et « 1 % bas » (les images les plus lentes) à partir des durées en secondes.
static func resumer(durees: PackedFloat64Array) -> Dictionary:
	if durees.is_empty():
		return {"ips_moyenne": 0.0, "ips_1pc_bas": 0.0, "images": 0}
	var triees := durees.duplicate()
	triees.sort()
	var total := 0.0
	for d: float in triees:
		total += d
	var nombre := maxi(1, int(ceil(triees.size() * 0.01)))
	var lentes := 0.0
	for i in nombre:
		lentes += triees[triees.size() - 1 - i]
	return {
		"ips_moyenne": snappedf(triees.size() / total, 0.1),
		"ips_1pc_bas": snappedf(nombre / lentes, 0.1),
		"images": triees.size(),
	}


static func rapport(machine: Dictionary, resultats: Array) -> String:
	var lignes: PackedStringArray = [
		"# Diagnostic VIGIE", "",
		"- Carte graphique : %s (%s)" % [machine["carte"], machine["type_carte"]],
		"- Processeur : %s (%d cœurs logiques)" % [machine["processeur"], machine["coeurs"]],
		"- RAM : %.1f Go" % machine["ram_go"],
		"- Espace libre : %.1f Go (disque : %s)" % [machine["libre_go"], machine["disque"]],
		"- Système : %s" % machine["systeme"], "",
		"| Niveau | Résolution | Images/s | 1 % bas | Objectif | Atteint |",
		"|---|---|---|---|---|---|",
	]
	for r: Dictionary in resultats:
		lignes.append("| %s | %s | %.1f | %.1f | %d | %s |" % [r["nom"], r["resolution"],
			r["ips_moyenne"], r["ips_1pc_bas"], r["objectif_ips"],
			"oui" if r["ips_moyenne"] >= r["objectif_ips"] else "NON"])
	return "\n".join(lignes) + "\n"


## Rapport court : il doit tenir dans une seule capture d'un téléphone en paysage.
static func rapport_mobile(appareil: Dictionary, resultats: Array) -> String:
	var lignes: PackedStringArray = [
		"Résultats VIGIE : fais une capture d'écran",
		"%s · %s · %s" % [appareil["modele"], appareil["ecran"], appareil["rendu"]],
		appareil["carte"],
	]
	for r: Dictionary in resultats:
		lignes.append("%s : %.0f images/s (au plus lent %.0f) · objectif %d %s" % [r["nom"],
			r["ips_moyenne"], r["ips_1pc_bas"], r["objectif_ips"],
			"atteint" if r["ips_moyenne"] >= r["objectif_ips"] - 1 else "NON atteint"])
	lignes.append("L'écran peut plafonner à 60 ou 120 images/s.")
	return "\n".join(lignes)
