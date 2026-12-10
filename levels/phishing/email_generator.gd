class_name EmailGenerator
extends RefCounted
## builds a level's emails from templates, using a seeded random number generator.
## the same seed always gives the same emails, with safe and dangerous links in the same places.
##
## a safe link is the template's real domain with https://.
## a dangerous link changes that domain in one way a phisher would: http:// instead of https://,
## a number for a letter (paypa1), a misspelling, the real name hidden inside a fake domain, or a fake look-alike name.

enum LinkKind { NONE, SAFE, DANGEROUS }

const NUMBERS_FOR_LETTERS := {"o": "0", "l": "1", "i": "1", "e": "3", "a": "4", "s": "5", "b": "8"}
const FAKE_HOSTS := ["secure-login.net", "account-verify.com", "help-center.info", "auth-check.co"]
const FAKE_SUFFIXES := ["-secure", "-login", "-support", "-verify"]
const FAKE_ENDINGS := [".co", ".cm", ".net", ".info"]

## templates: an Array of Dictionaries from the level's JSON file.
## link_chance: how often an email has a link. danger_chance: how often a link is dangerous.
static func generate(templates: Array, count: int, rng: RandomNumberGenerator,
		link_chance: float, danger_chance: float) -> Array[Dictionary]:
	var emails: Array[Dictionary] = []
	var deck: Array = []
	for i in count:
		# deal templates like cards, so the same one doesn't repeat until all have been used
		if deck.is_empty():
			deck = range(templates.size())
			_shuffle(deck, rng)
		var template: Dictionary = templates[deck.pop_back()]
		var email := {
			"sender": template.sender,
			"address": template.address,
			"subject": template.subject,
			"body": template.body,
			"link_prompt": template.get("link_prompt", "Click here:"),
			"link": "",
			"kind": LinkKind.NONE,
			"read": false,
			"clicked": false,
		}
		if rng.randf() < link_chance:
			var path: String = template.get("path", "/")
			if rng.randf() < danger_chance:
				email.kind = LinkKind.DANGEROUS
				email.link = make_dangerous(template.domain, path, rng)
			else:
				email.kind = LinkKind.SAFE
				email.link = "https://" + template.domain + path
		emails.append(email)
	return emails

## a phishing version of https://<domain><path>.
static func make_dangerous(domain: String, path: String, rng: RandomNumberGenerator) -> String:
	var dot := domain.find(".")
	var name := domain.substr(0, dot)
	var ending := domain.substr(dot) # ".com"
	match rng.randi_range(0, 4):
		0: # not secure
			return "http://" + domain + path
		1: # a number in place of a letter
			var spots: Array[int] = []
			for i in name.length():
				if NUMBERS_FOR_LETTERS.has(name[i]):
					spots.append(i)
			if not spots.is_empty():
				var i := spots[rng.randi_range(0, spots.size() - 1)]
				name = name.substr(0, i) + NUMBERS_FOR_LETTERS[name[i]] + name.substr(i + 1)
				return "https://" + name + ending + path
		2: # misspelled
			return "https://" + _misspell(name, rng) + ending + path
		3: # the real name inside someone else's domain
			return "https://" + domain + "." + FAKE_HOSTS[rng.randi_range(0, FAKE_HOSTS.size() - 1)] + path
		4: # a look-alike name or the wrong ending
			if rng.randf() < 0.5:
				return "https://" + name + FAKE_SUFFIXES[rng.randi_range(0, FAKE_SUFFIXES.size() - 1)] + ending + path
			var fake_ending: String = FAKE_ENDINGS[rng.randi_range(0, FAKE_ENDINGS.size() - 1)]
			if fake_ending != ending:
				return "https://" + name + fake_ending + path
	return "http://" + domain + path

## swaps two letters, doubles one, or drops one. never returns the name unchanged.
static func _misspell(name: String, rng: RandomNumberGenerator) -> String:
	for attempt in 10:
		var i := rng.randi_range(1, name.length() - 2)
		var result := name
		match rng.randi_range(0, 2):
			0:
				result = name.substr(0, i) + name[i + 1] + name[i] + name.substr(i + 2)
			1:
				result = name.substr(0, i) + name[i] + name.substr(i)
			2:
				result = name.substr(0, i) + name.substr(i + 1)
		if result != name:
			return result
	return name + name[-1]

## Array.shuffle() uses the global random numbers, so shuffle with the seeded ones instead.
static func _shuffle(array: Array, rng: RandomNumberGenerator) -> void:
	for i in range(array.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap = array[i]
		array[i] = array[j]
		array[j] = swap
