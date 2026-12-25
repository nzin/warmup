extends RefCounted
## The game's words in French and Spanish. The English text is the key, so English needs no
## entry: pass it to tr(). Song titles come from charts/titles.json and stay as they are.

const LANGUAGES: Array[String] = ["en", "fr", "es"]
const NAMES := {"en": "English", "fr": "Français", "es": "Español"}

## English: [French, Spanish]. Both speak to the player as "tu" / "tú".
const WORDS := {
	# The name of the game, the same in Spanish
	"Shake Your Booty": ["Bouges ton popotin", "Shake Your Booty"],

	# The menu
	"Start": ["Commencer", "Empezar"],
	"Players": ["Joueurs", "Jugadores"],
	"Player 1: %s, %s to run     Player 2: arrows, Enter to run": [
		"Joueur 1 : %s, %s pour courir     Joueur 2 : flèches, Entrée pour courir",
		"Jugador 1: %s, %s para correr     Jugador 2: flechas, Intro para correr"],
	"Player %d": ["Joueur %d", "Jugador %d"],
	"Player %d: %s": ["Joueur %d : %s", "Jugador %d: %s"],
	"Level": ["Niveau", "Nivel"],
	"Music": ["Musique", "Música"],
	"Language": ["Langue", "Idioma"],
	"Exit": ["Quitter", "Salir"],
	"easy": ["facile", "fácil"],
	"medium": ["moyen", "medio"],
	"hard": ["difficile", "difícil"],
	"Up / Down: move     Left / Right: change     Enter: choose": [
		"Haut / Bas : se déplacer     Gauche / Droite : changer     Entrée : valider",
		"Arriba / Abajo: moverse     Izquierda / Derecha: cambiar     Intro: elegir"],
	"Raise both hands: choose     Right hand: next line     Left hand: change": [
		"Lève les deux mains : valider     Main droite : ligne suivante     Main gauche : changer",
		"Levanta las dos manos: elegir     Mano derecha: línea siguiente     Mano izquierda: cambiar"],
	"Keys: arrows and Enter": ["Clavier : flèches et Entrée", "Teclas: flechas e Intro"],
	"     T: timing test (now %d ms)": ["     T : test de synchro (réglé sur %d ms)", "     T: prueba de ritmo (ahora %d ms)"],
	"No songs found.": ["Aucune musique trouvée.", "No se ha encontrado música."],
	"See \"The music\" and \"Make a chart\" in README.md.": [
		"Voir « The music » et « Make a chart » dans README.md.",
		"Consulta «The music» y «Make a chart» en README.md."],
	"Could not load %s": ["Impossible de charger %s", "No se ha podido cargar %s"],

	# Before and during a song
	# What a long combo earns
	"Warming up!": ["Ça chauffe !", "¡Calentando!"],
	"Shake it!": ["Remue-toi !", "¡Muévelo!"],
	"Booty on fire!": ["Popotin en feu !", "¡Trasero en llamas!"],
	"Crossfit legend!": ["Légende du CrossFit !", "¡Leyenda del CrossFit!"],
	"Unstoppable! ×%d": ["Inarrêtable ! ×%d", "¡Imparable! ×%d"],
	"Keep going!": ["On continue !", "¡No pares!"],

	"Ready!": ["Prêt !", "¡Listo!"],
	"JUMP": ["SAUTE", "SALTA"],
	"SQUAT": ["SQUAT", "AGÁCHATE"],
	"RUN": ["COURS", "CORRE"],
	"LEFT PUNCH": ["POING GAUCHE", "PUÑO IZQ."],
	"RIGHT PUNCH": ["POING DROIT", "PUÑO DER."],
	"Perfect": ["Parfait", "Perfecto"],
	"Good": ["Bien", "Bien"],
	"Miss": ["Raté", "Fallo"],
	"Hit %d    Missed %d": ["Réussis %d    Ratés %d", "Aciertos %d    Fallos %d"],
	"Paused": ["Pause", "Pausa"],
	"Raise both hands or Esc: back": ["Lève les deux mains ou Échap : retour", "Levanta las dos manos o Esc: volver"],
	"     K: play with the keyboard": ["     K : jouer au clavier", "     K: jugar con el teclado"],
	"Keep both hands up to stop": ["Garde les deux mains levées pour arrêter", "Mantén las dos manos arriba para parar"],
	"Esc: back": ["Échap : retour", "Esc: volver"],
	"K: go on with the keyboard     Esc: back": ["K : continuer au clavier     Échap : retour", "K: seguir con el teclado     Esc: volver"],
	"%d perfect, %d good, %d missed": [
		"%d parfaits, %d bien, %d ratés",
		"%d perfectos, %d bien, %d fallos"],
	"Next: %s": ["Ensuite : %s", "Siguiente: %s"],

	# The timing test
	"Timing test: jump on each click": ["Test de synchro : saute à chaque clic", "Prueba de ritmo: salta con cada clic"],
	"Jump": ["Saut", "Salto"],
	"Timing set to %d ms, from %d jumps": ["Synchro réglée sur %d ms, d'après %d sauts", "Ritmo ajustado a %d ms, con %d saltos"],
	"I saw %d of %d jumps: timing unchanged": [
		"J'ai vu %d sauts sur %d : réglage inchangé",
		"He visto %d de %d saltos: ajuste sin cambios"],
	"Raise both hands, or press Enter: back to the menu": [
		"Lève les deux mains, ou Entrée : retour au menu",
		"Levanta las dos manos, o Intro: volver al menú"],

	# The results
	"RESULTS": ["RÉSULTATS", "RESULTADOS"],
	"Song": ["Musique", "Canción"],
	"Missed": ["Ratés", "Fallos"],
	"Total": ["Total", "Total"],
	"Jumps": ["Sauts", "Saltos"],
	"Squats": ["Squats", "Sentadillas"],
	"Punches": ["Coups de poing", "Puñetazos"],
	"Run": ["Course", "Carrera"],
	"Hit %d%%": ["Réussite %d%%", "Aciertos %d%%"],
	"Back to the menu: press Enter": ["Retour au menu : Entrée", "Volver al menú: Intro"],
	"Back to the menu: raise both hands, or press Enter": [
		"Retour au menu : lève les deux mains, ou Entrée",
		"Volver al menú: levanta las dos manos, o Intro"],

	# The camera
	"Starting the camera...": ["Démarrage de la caméra...", "Iniciando la cámara..."],
	"Allow camera access if macOS asks": ["Autorise l'accès à la caméra si macOS le demande", "Permite el acceso a la cámara si macOS lo pide"],
	"No camera image. Check System Settings > Privacy & Security > Camera.": [
		"Pas d'image de la caméra. Vérifie Réglages Système > Confidentialité et sécurité > Appareil photo.",
		"La cámara no da imagen. Revisa Ajustes del Sistema > Privacidad y seguridad > Cámara."],
	"The camera stopped sending images.": ["La caméra n'envoie plus d'images.", "La cámara ha dejado de enviar imágenes."],
	"Port %d is busy. Is another copy running?": [
		"Le port %d est occupé. Une autre copie est-elle ouverte ?",
		"El puerto %d está ocupado. ¿Hay otra copia abierta?"],
	"Tracker not installed. Run \"uv sync\" in the tracker folder.": [
		"Suivi non installé. Lance « uv sync » dans le dossier tracker.",
		"El seguimiento no está instalado. Ejecuta «uv sync» en la carpeta tracker."],
	"The tracker stopped. See %s": ["Le suivi s'est arrêté. Voir %s", "El seguimiento se ha parado. Consulta %s"],
	"Hold still...": ["Ne bouge plus...", "No te muevas..."],
	"Hold still... %d%%": ["Ne bouge plus... %d%%", "No te muevas... %d%%"],
	"No one in view": ["Personne en vue", "No se ve a nadie"],
	"Ready": ["Prêt", "Listo"],
	"I cannot see your hips": ["Je ne vois pas tes hanches", "No veo tus caderas"],
	"Lower your arms": ["Baisse les bras", "Baja los brazos"],
	"Step back until your hips show": ["Recule jusqu'à ce qu'on voie tes hanches", "Aléjate hasta que se vean tus caderas"],
	"I need room below your hips: step back or tilt the screen": [
		"Il me faut de la place sous tes hanches : recule ou incline l'écran",
		"Necesito espacio bajo tus caderas: aléjate o inclina la pantalla"],
}

static var _installed := false


## Hands the words to Godot, once. TranslationServer.set_locale() then picks the language.
static func install() -> void:
	if _installed:
		return
	_installed = true
	for index in LANGUAGES.size() - 1:
		var translation := Translation.new()
		translation.locale = LANGUAGES[index + 1]
		for english: String in WORDS:
			translation.add_message(english, WORDS[english][index])
		TranslationServer.add_translation(translation)
