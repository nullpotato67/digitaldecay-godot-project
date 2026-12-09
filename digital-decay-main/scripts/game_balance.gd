class_name GameBalance
extends RefCounted

## Balance data for Digital Decay.
## Source: ActionTime.xlsx (storage, action and size tables) and
## Files_information.xlsx (file catalog). Edit the numbers here to rebalance.

# --- Storage ---------------------------------------------------------------
# capacity_mb: drive size. speed: action time multiplier (higher = slower).
# daily_decay: integrity points lost per day by every file stored on the drive.
const STORAGES := {
	"internal": {"name": "Internal Drive", "capacity_mb": 16000.0, "speed": 0.90, "daily_decay": 1.0},
	"external": {"name": "External Drive", "capacity_mb": 48000.0, "speed": 1.00, "daily_decay": 1.5},
	"cloud": {"name": "Cloud Storage", "capacity_mb": 96000.0, "speed": 1.15, "daily_decay": 0.5},
	"local": {"name": "Local Server", "capacity_mb": 256000.0, "speed": 0.95, "daily_decay": 1.0},
	"usb": {"name": "USB", "capacity_mb": 24000.0, "speed": 1.20, "daily_decay": 2.0},
}

# --- Actions ---------------------------------------------------------------
# base: seconds. scales: multiplied by the file size multiplier.
# needs_space: the target drive must have room for the file.
const ACTIONS := {
	"verify": {"base": 5.0, "scales": true, "needs_space": false},
	"store": {"base": 8.0, "scales": true, "needs_space": true},
	"repair": {"base": 13.0, "scales": true, "needs_space": false},
	"backup": {"base": 10.0, "scales": true, "needs_space": true},
	"delete": {"base": 3.0, "scales": false, "needs_space": false},
}

# --- File size tiers (from MB, time multiplier) ------------------------------
const SIZE_TIERS := [
	{"name": "Tiny", "from_mb": 0.0, "multiplier": 0.8},
	{"name": "Small", "from_mb": 1.0, "multiplier": 1.0},
	{"name": "Medium", "from_mb": 100.0, "multiplier": 1.25},
	{"name": "Large", "from_mb": 10000.0, "multiplier": 1.5},
	{"name": "Huge", "from_mb": 100000.0, "multiplier": 2.0},
]

const FULL_SCAN_SECONDS_PER_FILE: float = 3.0

# --- Starting integrity ------------------------------------------------------
# About 5% of files start below 50%, about another 5% between 50% and 74%
# (so about 10% start below 75%). Everything else starts at 75-100%.
const START_BELOW_50_CHANCE: float = 0.05
const START_BELOW_75_CHANCE: float = 0.10


static func storage_name(storage_id: String) -> String:
	return STORAGES.get(storage_id, {}).get("name", storage_id)

static func storage_capacity_gb(storage_id: String) -> float:
	return float(STORAGES.get(storage_id, {}).get("capacity_mb", 0.0)) / 1000.0

static func storage_speed(storage_id: String) -> float:
	return float(STORAGES.get(storage_id, {}).get("speed", 1.0))

## Storage Stats levels out of 5 (half steps), from the StorageStats art:
## [Capacity, Security, Accessibility, Performance]. Kept here so upgrades can raise them.
const STORAGE_LEVELS := {
	"internal": [2.0, 2.5, 5.0, 5.0],
	"external": [3.0, 3.5, 4.0, 3.5],
	"cloud": [4.0, 3.0, 2.0, 3.0],
	"local": [4.5, 3.5, 2.5, 4.0],
	"usb": [1.0, 4.0, 4.0, 2.0],
}

## Storage repair time: faster for higher Performance level (5 -> 45 s, 1 -> 90 s).
## Internal 45 s, Local Server 56 s, External 62 s, Cloud 68 s, USB 79 s.
static func storage_repair_seconds(storage_id: String) -> float:
	var performance: float = float(storage_levels(storage_id)[3])
	return round(90.0 - (clampf(performance, 1.0, 5.0) - 1.0) / 4.0 * 45.0)

static func storage_id_for_name(display_name: String) -> String:
	for storage_id in STORAGES:
		if STORAGES[storage_id].get("name", "") == display_name:
			return storage_id
	return ""

static func storage_levels(storage_id: String) -> Array:
	return STORAGE_LEVELS.get(storage_id, [0.0, 0.0, 0.0, 0.0])

static func storage_daily_decay(storage_id: String) -> float:
	return float(STORAGES.get(storage_id, {}).get("daily_decay", 0.0)) + storage_health_decay_penalty(storage_id)

## Each storage's own health (100 = default). A storage repair cut short by the
## power outage costs 10%; a completed repair restores it to 100%.
static var storage_health: Dictionary = {}

## +1% daily file degradation for every full 10% of storage health lost.
static func storage_health_decay_penalty(storage_id: String) -> float:
	var health: float = float(storage_health.get(storage_id, 100.0))
	return floor((100.0 - health + 0.001) / 10.0)

static func size_multiplier(size_mb: float) -> float:
	var multiplier := 1.0
	for tier in SIZE_TIERS:
		if size_mb >= float(tier["from_mb"]):
			multiplier = float(tier["multiplier"])
	return multiplier

## Seconds an action takes. storage_id is the drive the action runs on: the
## target drive for Store/Backup, the file's current drive for the rest
## (no multiplier for files still in Incoming Files).
static func action_seconds(action: String, size_mb: float, storage_id: String = "") -> float:
	var data: Dictionary = ACTIONS.get(action, {"base": 3.0, "scales": false})
	var seconds := float(data["base"])
	if data["scales"]:
		seconds *= size_multiplier(size_mb)
	if not storage_id.is_empty():
		seconds *= storage_speed(storage_id)
	return seconds

static func roll_starting_integrity() -> float:
	var roll := randf()
	if roll < START_BELOW_50_CHANCE:
		return randf_range(20.0, 49.0)
	if roll < START_BELOW_75_CHANCE:
		return randf_range(50.0, 74.0)
	return randf_range(75.0, 100.0)

# --- Risk status (point system) ---------------------------------------------
const RISK_LOW := "Low"
const RISK_MODERATE := "Moderate"
const RISK_HIGH := "High"

static func risk_points(integrity: float, backups: int, format_supported: bool) -> int:
	var points := 0
	if integrity < 50.0:
		points += 6
	elif integrity < 75.0:
		points += 3
	if backups <= 0:
		points += 2
	elif backups == 1:
		points += 1
	if not format_supported:
		points += 2
	return points

## Threats detected always means High risk.
static func risk_status(integrity: float, backups: int, format_supported: bool, threat_detected: bool) -> String:
	if threat_detected:
		return RISK_HIGH
	var points := risk_points(integrity, backups, format_supported)
	if points >= 6:
		return RISK_HIGH
	if points >= 3:
		return RISK_MODERATE
	return RISK_LOW

# --- File catalog (Digital_Decay_Files_2.xlsx, FILES sheet) -------------------
# icon: pdf, zip, text, image, img, sheet, video, audio
# arrival_day (optional): the file always arrives on that day. Tel Sarun (Day 2),
# Soundspace (Day 3) and Eastside (Day 5) are fixed so that every file of Week 1
# can never all fit on the drives: players have to delete something by Day 5.
const FILE_CATALOG := [
	{"name": "X-ray_and_electron_emission_from_peeling_adhesive_tape.pdf", "icon": "pdf", "subject": "Technology/Science", "size_mb": 3.5, "created": "06/21/2024", "description": "A research paper about the mechanism behind peeling adhesive tape in a vacuum chamber to generate high-energy x-rays and electron emission through triboelectric charging and electrostatic discharge.", "virus": false, "format_supported": true, "event": false},
	{"name": "DailyScience_dinosaurs_may_have_been_eating_seaweeds.pdf", "icon": "pdf", "subject": "Technology/Science", "size_mb": 5.2, "created": "11/12/2026", "description": "PDF capture of a DailyScience article on a study suggesting seaweed may have been part of some dinosaurs' diet.", "virus": false, "format_supported": true, "event": false},
	{"name": "Printer_driver_v2.1.4_win98.zip", "icon": "zip", "subject": "Technology/Science", "size_mb": 18.0, "created": "04/11/1998", "description": "Driver for an inkjet printer that hasn't existed for two decades.", "virus": false, "format_supported": true, "event": false},
	{"name": "Product_manual_Sunkinet_lamp_model_FX200.pdf", "icon": "pdf", "subject": "Technology/Science", "size_mb": 2.2, "created": "04/03/2009", "description": "A 24-page manual for a desk lamp, translated into eight languages. Page 6 has a misprinted diagram of an unrelated toaster.", "virus": false, "format_supported": true, "event": false},
	{"name": "Blueberry_Pi_weather_station_setup.md", "icon": "text", "subject": "Technology/Science", "size_mb": 0.007, "created": "03/18/2018", "description": "Step-by-step notes for building a mini weather station. The code reads from the wrong pin, so the sensor never returns a single reading.", "virus": false, "format_supported": true, "event": false},
	{"name": "Reply_all_storm_Northwind_Global_offices.eml", "icon": "text", "subject": "Technology/Science", "size_mb": 0.028, "created": "08/08/2012", "description": "Email thread where one employee accidentally replied to all 40,000 Northwind Global staff. Thousands of \"please remove me from this thread\" replies followed, freezing the company's email servers across 11 different countries for three days.", "virus": false, "format_supported": true, "event": false},
	{"name": "Lake_Naivasha_Rare_Plants_Field_Guide.tif", "icon": "image", "subject": "Nature/Environment", "size_mb": 1200.0, "created": "04/18/1996", "description": "High-resolution scans of an annotated regional guide to endangered wetland plants around Lake Naivasha.", "virus": false, "format_supported": true, "event": false},
	{"name": "US_Drought_Monitor_California_record_D4_July_2014.csv", "icon": "sheet", "subject": "Nature/Environment", "size_mb": 1.6, "created": "07/31/2014", "description": "Weekly data from the U.S. Drought Monitor, covering the week California's first exceptional drought (D4) spread across more than half of the state.", "virus": false, "format_supported": true, "event": false},
	{"name": "Fading_Forest_of_the_Sea.mp4", "icon": "video", "subject": "Nature/Environment", "size_mb": 56000.0, "created": "09/14/2017", "description": "An independent documentary following two divers who filmed a Caribbean coral reef throughout the 2016 heat wave, documenting its fade from vibrant colors to white.", "virus": false, "format_supported": true, "event": false},
	{"name": "IMG_4471.HEIC", "icon": "image", "subject": "Nature/Environment", "size_mb": 2.8, "created": "10/03/2019", "description": "A blurry photo of a squirrel on a fence, taken through a kitchen window.", "virus": false, "format_supported": true, "event": false},
	{"name": "National_park_visitor_counts_1991-1995.xlsx", "icon": "sheet", "subject": "Nature/Environment", "size_mb": 1.9, "created": "06/18/1996", "description": "Recorded yearly visitor totals for 63 national parks, with one blank row for the year when a wildfire closed several parks.", "virus": false, "format_supported": true, "event": false},
	{"name": "Last_recorded_song_Kauri_honeyeater_1987.wav", "icon": "audio", "subject": "Nature/Environment", "size_mb": 21.0, "created": "04/18/1987", "description": "A two-minute audio recording of a male Kauri honeyeater singing for a mate that never answered. It is the last known recording of the species before it went extinct.", "virus": false, "format_supported": true, "event": false},
	{"name": "Northbridge_Employment_Survey_2015.xlsx", "icon": "sheet", "subject": "Politics/Government", "size_mb": 5.6, "created": "01/09/2015", "description": "Employment survey compiled by the Northbridge City Labor Office, categorized by age, industry, income, and district.", "virus": false, "format_supported": true, "event": false},
	{"name": "Warren_water_crisis_DEG_emails_FOIA.pdf", "icon": "pdf", "subject": "Politics/Government", "size_mb": 12.4, "created": "01/20/2007", "description": "A PDF of emails released by state officials about the Warren water crisis. It shows staff discussing lead test results months before residents were warned.", "virus": false, "format_supported": true, "event": false},
	{"name": "Metro_transit_ridership_by_station_2015-2019.csv", "icon": "sheet", "subject": "Politics/Government", "size_mb": 12.4, "created": "02/11/2020", "description": "Daily ridership counts for all 94 stations of York City metro system, published by the transit department on its open-data portal.", "virus": false, "format_supported": true, "event": false},
	{"name": "State_senate_bill_SB_1142_draft.rtf", "icon": "text", "subject": "Politics/Government", "size_mb": 0.052, "created": "02/11/2008", "description": "A draft bill requiring all public buildings to install water-bottle refill stations, which died in committee.", "virus": false, "format_supported": true, "event": false},
	{"name": "Parliament_question_time_transcript_excerpt.rtf", "icon": "text", "subject": "Politics/Government", "size_mb": 0.031, "created": "11/16/2005", "description": "A transcript of a heated question time session over the quality of school lunches.", "virus": false, "format_supported": true, "event": false},
	{"name": "Election_campaign_poster_vote_Ruiz.png", "icon": "img", "subject": "Politics/Government", "size_mb": 3.2, "created": "09/12/2016", "description": "PNG file of a city council campaign poster that says \"Vote Ruiz: I Don't Want to Be Here\".", "virus": false, "format_supported": true, "event": false},
	{"name": "Ea-nasir_complaint_tablet_British_Museum_3D_scan.zip", "icon": "zip", "subject": "History", "size_mb": 3200.0, "created": "06/09/2009", "description": "A 3D scan of a clay tablet containing a complaint about bad copper sold by the merchant Ea-nāṣir.", "virus": false, "format_supported": true, "event": false},
	{"name": "Eastside_Food_Desert.mp4", "icon": "video", "subject": "History", "size_mb": 64000.0, "created": "03/11/2018", "description": "Documentary footage following a neighborhood after its last grocery store closed, leaving thousands of residents miles from fresh food.", "virus": false, "format_supported": true, "event": false, "arrival_day": 5},
	{"name": "Museum_audio_guide_gallery_12.m4a", "icon": "audio", "subject": "History", "size_mb": 5.4, "created": "06/05/2014", "description": "An audio guide track for a national museum's clock gallery, discussing the design trends of 18th-century horology, narrated over soft ticking.", "virus": false, "format_supported": true, "event": false},
	{"name": "Ancient_city_of_Tel_Sarun_excavation_photos.zip", "icon": "zip", "subject": "History", "size_mb": 92000.0, "created": "09/12/2006", "description": "9,000 dig-site photos from the excavation of a 4,000-year-old trading city. The site was later destroyed in a conflict.", "virus": false, "format_supported": true, "event": false, "arrival_day": 2},
	{"name": "Kessmoor_flood_1953_survivor_testimonies.wav", "icon": "audio", "subject": "History", "size_mb": 24000.0, "created": "11/14/1968", "description": "Recorded interviews with 22 survivors of the 1953 Kessmoor dam collapse, which wiped out four valley towns overnight. These are the only first-hand accounts left.", "virus": false, "format_supported": true, "event": false},
	{"name": "Old_town_hall_fire_newspaper_clipping_transcription.txt", "icon": "text", "subject": "History", "size_mb": 0.004, "created": "02/22/1983", "description": "Transcription of an 1899 article about a fire that destroyed the town hall. The article points to an unattended oil lamp as the culprit.", "virus": false, "format_supported": true, "event": false},
	{"name": "Soundspace_web_archive_2003-2010.zip", "icon": "zip", "subject": "Culture/Internet", "size_mb": 220000.0, "created": "02/27/2010", "description": "A web archive of SoundSpace weeks before a critical error during server migration wiped out the entire site. Holds about 1.2 million songs.", "virus": false, "format_supported": true, "event": false, "arrival_day": 3},
	{"name": "Reaction_memes_folder_2016.zip", "icon": "zip", "subject": "Culture/Internet", "size_mb": 256.0, "created": "03/21/2016", "description": "972 images of memes that were popular during 2015-2016. One of them is a drawing of a sad-looking frog.", "virus": false, "format_supported": true, "event": false},
	{"name": "Pixelpals_pet_save_data_user_08812.json", "icon": "text", "subject": "Culture/Internet", "size_mb": 0.014, "created": "12/31/2012", "description": "Save data of a virtual pet named \"Mochi\" from a game called Pixelpals, level 87 and last fed 3,612 days ago.", "virus": false, "format_supported": true, "event": false},
	{"name": "Old_family_recipe_box_index_card_transcriptions.txt", "icon": "text", "subject": "Culture/Internet", "size_mb": 0.012, "created": "12/18/2015", "description": "Transcript of 70 recipes from a 1950s index-card box, all individually typed by hand, including the previous owner's notes like \"substitute coffee powder with black tea leaves.\"", "virus": false, "format_supported": true, "event": false},
	{"name": "Ashen_Ones_guild_rules_v3.txt", "icon": "text", "subject": "Culture/Internet", "size_mb": 0.004, "created": "06/30/2007", "description": "The third rendition of the guild rules for \"Ashen Ones\", a 50-member group in the MMORPG Realm of Ember. Covers raid schedules, fair trading between members, and a strict \"no drama in guild chat\" policy.", "virus": false, "format_supported": true, "event": false},
	{"name": "Lottery_winning_numbers_1995-2015.csv", "icon": "sheet", "subject": "Culture/Internet", "size_mb": 0.98, "created": "01/02/2016", "description": "Records spanning twenty years of bi-weekly state lottery draws. On June 26, 2001, every winning number was a multiple of 5.", "virus": false, "format_supported": true, "event": false},
	{"name": "Reelscore_top_1000_films_ratings_2009-2019.xlsx", "icon": "sheet", "subject": "Arts/Entertainment", "size_mb": 23.6, "created": "01/03/2020", "description": "An export from the movie review site Reelscore with the 1,000 highest-rated films of the decade, including critic scores, audience scores and comments.", "virus": false, "format_supported": true, "event": false},
	{"name": "Harborline_radio_Late_Night_Mystery_Hour_ep57.mp3", "icon": "audio", "subject": "Arts/Entertainment", "size_mb": 14.0, "created": "09/14/2012", "description": "A 40-minute episode of Late Night Mystery Hour, an audio drama on local station Harborline 98.1, in which listeners call in to guess the culprit. The station went off the air in 2016.", "virus": false, "format_supported": true, "event": false},
	{"name": "Cooking_Down_Memory_Lane_ep_118.avi", "icon": "video", "subject": "Arts/Entertainment", "size_mb": 4600.0, "created": "11/18/2004", "description": "Episode 118 of Cooking Down Memory Lane, a cooking show where the host tries to recreate dishes from viewers' memories. In this episode, a caller describes a berry pastry his childhood friend's mom used to bake.", "virus": false, "format_supported": true, "event": false},
	{"name": "The_Ferryman_painting_scan.jpg", "icon": "image", "subject": "Arts/Entertainment", "size_mb": 48.2, "created": "06/14/2011", "description": "A high-resolution scan of the painting The Ferryman, made before it was stolen from the Halden Museum in 2013 and never recovered.", "virus": false, "format_supported": true, "event": false},
	{"name": "Happy_Hour_of_the_Dead_pilot.mp4", "icon": "video", "subject": "Arts/Entertainment", "size_mb": 22000.0, "created": "10/27/2016", "description": "Pilot episode of an adult animation about three office workers surviving a zombie apocalypse. Aired once on NiteNetwork before being cancelled.", "virus": false, "format_supported": true, "event": false},
	{"name": "Velvet_Static_poster_scan_1978.tiff", "icon": "image", "subject": "Arts/Entertainment", "size_mb": 22.6, "created": "07/12/2001", "description": "A high-resolution scan of a hand-printed poster for the rock band Velvet Static's last show on August 19, 1978. The ink is fading at the edges, and there are some minor scratches.", "virus": false, "format_supported": true, "event": false},
	{"name": "666kHz_demo_build_0.9.zip", "icon": "zip", "subject": "Arts/Entertainment", "size_mb": 9600.0, "created": "09/18/2015", "description": "A demo of the first-person horror game 666 kHz, set in an abandoned radio station where players receive cryptic transmissions, released for a Halloween indie game showcase.", "virus": false, "format_supported": true, "event": false},
	{"name": "Lanternfall_beta_TESTER_ACCESS.zip", "icon": "zip", "subject": "Arts/Entertainment", "size_mb": 38.0, "created": "10/05/2026", "description": "An early-access beta of the indie adventure game Lanternfall, set in a coastal town where the lighthouses have gone dark, released for an autumn indie game festival.", "virus": true, "format_supported": true, "event": false},
]
