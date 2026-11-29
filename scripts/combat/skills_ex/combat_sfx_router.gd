class_name CombatSfxRouter
extends RefCounted
## 1:1 original SWF StartSound router for all 66 assigned EX/2nd-Awakening/Weapon-EX/Base-Combat sounds.
## Plays imported res://assets/audio/ex_skills/sfx_<id>.mp3 streams through AudioDirector.play_stream()
## with exact Flash SOUNDINFO inPoint/outPoint timing, without touching data/asset_catalog.json.

const SAMPLE_RATE := 44100.0

## Exact registry of all 66 assigned sounds (43 core + 13 general FX + 10 hit/combo/component).
const SOUNDS := {
	# --- 10 Hit / Combo / Component Sounds ---
	438: {"group": "hit10", "path": "res://assets/audio/ex_skills/sfx_438.mp3", "in_point": 0, "out_point": 0, "owner": 534, "frames": [33, 80], "usage": "crt3 2覺 萬劍歸宗(534 이기홀딩) rapid slash volley"},
	489: {"group": "hit10", "path": "res://assets/audio/ex_skills/sfx_489.mp3", "in_point": 0, "out_point": 0, "owner": 534, "frames": [137, 141, 146], "usage": "crt3 2覺 萬劍歸宗(534 이기홀딩) heavy slash trio"},
	500: {"group": "hit10", "path": "res://assets/audio/ex_skills/sfx_500.mp3", "in_point": 0, "out_point": 0, "owner": 534, "frames": [162], "usage": "crt3 2覺 萬劍歸宗(534 이기홀딩) cross-screen slash"},
	522: {"group": "hit10", "path": "res://assets/audio/ex_skills/sfx_522.mp3", "in_point": 0, "out_point": 0, "owner": 534, "frames": [182], "usage": "crt3 2覺 萬劍歸宗(534 이기홀딩) final explosion buildup"},
	859: {"group": "hit10", "path": "res://assets/audio/ex_skills/sfx_859.mp3", "in_point": 0, "out_point": 0, "owner": 860, "frames": [2], "usage": "crt2 Master EX 血爆(860 블러드붐) detonation"},
	1141: {"group": "hit10", "path": "res://assets/audio/ex_skills/sfx_1141.mp3", "in_point": 0, "out_point": 0, "owner": 1142, "frames": [15], "usage": "crt0 Master EX 危險逼近(1142 데인저클로즈) artillery blast"},
	1286: {"group": "hit10", "path": "res://assets/audio/ex_skills/sfx_1286.mp3", "in_point": 0, "out_point": 0, "owner": 1301, "frames": [2], "usage": "crt0 2覺 超新星核爆(1305->1301@f11) core deployment"},
	1297: {"group": "hit10", "path": "res://assets/audio/ex_skills/sfx_1297.mp3", "in_point": 0, "out_point": 0, "owner": 1301, "frames": [25], "usage": "crt0 2覺 超新星核爆(1305->1301@f34) plasma pulse barrage"},
	1300: {"group": "hit10", "path": "res://assets/audio/ex_skills/sfx_1300.mp3", "in_point": 0, "out_point": 0, "owner": 1301, "frames": [84], "usage": "crt0 2覺 超新星核爆(1305->1301@f93) supernova finale"},
	1309: {"group": "hit10", "path": "res://assets/audio/ex_skills/sfx_1309.mp3", "in_point": 0, "out_point": 0, "owner": 1310, "frames": [2], "usage": "Shared miss/evade popup (1310 스턱)"},

	# --- 13 General Battle FX Sounds ---
	765: {"group": "general13", "path": "res://assets/audio/ex_skills/sfx_765.mp3", "in_point": 0, "out_point": 0, "owner": 766, "frames": [2], "usage": "Shared freeze shatter/proc (768 빙결 -> 766@f2)"},
	3980: {"group": "general13", "path": "res://assets/audio/ex_skills/sfx_3980.mp3", "in_point": 0, "out_point": 0, "owner": 3984, "frames": [8, 11, 14, 17, 20, 23, 26], "usage": "crt3 Master EX 心劍充能追擊(3984 심검충전) 7-hit slash"},
	3987: {"group": "general13", "path": "res://assets/audio/ex_skills/sfx_3987.mp3", "in_point": 0, "out_point": 0, "owner": 3988, "frames": [2], "usage": "crt3 2覺 劍陣貫穿受擊(3988 이기타격)"},
	4116: {"group": "general13", "path": "res://assets/audio/ex_skills/sfx_4116.mp3", "in_point": 0, "out_point": 0, "owner": 4118, "frames": [2], "usage": "HUD item/weapon acquisition chime (4118@f2)"},
	4132: {"group": "general13", "path": "res://assets/audio/ex_skills/sfx_4132.mp3", "in_point": 0, "out_point": 0, "owner": 4133, "frames": [5], "usage": "crt1 H-skill voice cue (4133@f5)"},
	4135: {"group": "general13", "path": "res://assets/audio/ex_skills/sfx_4135.mp3", "in_point": 0, "out_point": 0, "owner": 4136, "frames": [4], "usage": "crt1 W-skill voice cue (4136@f4)"},
	4481: {"group": "general13", "path": "res://assets/audio/ex_skills/sfx_4481.mp3", "in_point": 0, "out_point": 0, "owner": 4491, "frames": [2], "usage": "crt0 1覺 黑玫瑰召喚語音 (4491@f2)"},
	4488: {"group": "general13", "path": "res://assets/audio/ex_skills/sfx_4488.mp3", "in_point": 0, "out_point": 0, "owner": 4491, "frames": [3], "usage": "crt0 1覺 黑玫瑰集火語音 (4491@f3)"},
	4764: {"group": "general13", "path": "res://assets/audio/ex_skills/sfx_4764.mp3", "in_point": 0, "out_point": 0, "owner": 4765, "frames": [4], "usage": "crt0 EX 飛翔C4(4777->4765@f4) C4 release click"},
	4893: {"group": "general13", "path": "res://assets/audio/ex_skills/sfx_4893.mp3", "in_point": 0, "out_point": 0, "owner": 4900, "frames": [1], "usage": "crt1 Master EX 疾風驟雨(4917->4900@f1) gunfire burst 1"},
	4896: {"group": "general13", "path": "res://assets/audio/ex_skills/sfx_4896.mp3", "in_point": 0, "out_point": 0, "owner": 4900, "frames": [3], "usage": "crt1 Master EX 疾風驟雨(4917->4900@f3) gunfire burst 2"},
	4899: {"group": "general13", "path": "res://assets/audio/ex_skills/sfx_4899.mp3", "in_point": 0, "out_point": 0, "owner": 4900, "frames": [5], "usage": "crt1 Master EX 疾風驟雨(4917->4900@f5) gunfire burst 3"},
	5767: {"group": "general13", "path": "res://assets/audio/ex_skills/sfx_5767.mp3", "in_point": 0, "out_point": 0, "owner": 5774, "frames": [3], "usage": "crt3 2覺 萬劍歸宗被動飛劍射出(5774 방출@f3)"},

	# --- 43 Core Skill Sounds ---
	688: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_688.mp3", "in_point": 3300, "out_point": 0, "owner": 691, "frames": [1], "usage": "crt0 w5 冰錐觸發 (691 아이스니들@f1 in=3300; 4648@f27; 4797@f2)"},
	4548: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_4548.mp3", "in_point": 0, "out_point": 0, "owner": 4549, "frames": [2], "usage": "crt0 爆炎彈上膛增益 (4549@f2)"},
	4559: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_4559.mp3", "in_point": 0, "out_point": 0, "owner": 4560, "frames": [2], "usage": "crt0 銀彈上膛增益 (4560@f2)"},
	4633: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_4633.mp3", "in_point": 0, "out_point": 0, "owner": 4917, "frames": [38, 46, 54, 62], "usage": "crt1 Master EX 疾風驟雨(4917@f38,46,54,62) / crt0 4637@f27"},
	4658: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_4658.mp3", "in_point": 0, "out_point": 0, "owner": 4668, "frames": [26], "usage": "crt0 2覺 超新星核爆施放語音A(4668@f26)"},
	4659: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_4659.mp3", "in_point": 0, "out_point": 0, "owner": 4668, "frames": [26], "usage": "crt0 2覺 超新星核爆施放音效B(4668@f26)"},
	4667: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_4667.mp3", "in_point": 0, "out_point": 0, "owner": 4668, "frames": [41], "usage": "crt0 2覺 超新星核爆投擲(4668@f41)"},
	4762: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_4762.mp3", "in_point": 0, "out_point": 0, "owner": 5114, "frames": [54, 69], "usage": "crt1 EX 極限多重爆頭(5114@f54,69) / crt0 EX 飛翔C4(4765@f2 in=2350)"},
	4763: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_4763.mp3", "in_point": 0, "out_point": 0, "owner": 5114, "frames": [30, 49, 59, 64], "usage": "crt1 EX 極限多重爆頭(5114@f30,49 in=3000,59,64 in=3000) / crt0 4765@f3 in=3100"},
	4877: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_4877.mp3", "in_point": 0, "out_point": 0, "owner": 4917, "frames": [20], "usage": "crt1 Master EX 疾風驟雨起手(4917@f20)"},
	4916: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_4916.mp3", "in_point": 0, "out_point": 0, "owner": 4917, "frames": [53], "usage": "crt1 Master EX 疾風驟雨收尾(4917@f53)"},
	4958: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_4958.mp3", "in_point": 0, "out_point": 0, "owner": 5073, "frames": [32], "usage": "crt1 2覺 第七翼動起手(5073@f32)"},
	4990: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_4990.mp3", "in_point": 0, "out_point": 0, "owner": 5073, "frames": [44, 62, 66], "usage": "crt1 2覺 第七翼動滑步射擊A(5073@f44,62,66)"},
	5008: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5008.mp3", "in_point": 0, "out_point": 0, "owner": 5073, "frames": [48, 68], "usage": "crt1 2覺 第七翼動滑步射擊B(5073@f48,68)"},
	5014: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5014.mp3", "in_point": 0, "out_point": 0, "owner": 5073, "frames": [53, 71], "usage": "crt1 2覺 第七翼動回旋連射A(5073@f53,71)"},
	5015: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5015.mp3", "in_point": 0, "out_point": 0, "owner": 5073, "frames": [54, 55, 74], "usage": "crt1 2覺 第七翼動回旋連射B(5073@f54,55,74)"},
	5023: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5023.mp3", "in_point": 0, "out_point": 0, "owner": 5073, "frames": [60], "usage": "crt1 2覺 第七翼動突進(5073@f60)"},
	5028: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5028.mp3", "in_point": 0, "out_point": 0, "owner": 5073, "frames": [63], "usage": "crt1 2覺 第七翼動翻轉(5073@f63)"},
	5036: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5036.mp3", "in_point": 0, "out_point": 0, "owner": 5073, "frames": [77], "usage": "crt1 2覺 第七翼動集束爆發(5073@f77)"},
	5037: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5037.mp3", "in_point": 0, "out_point": 0, "owner": 5073, "frames": [85], "usage": "crt1 2覺 第七翼動蓄力瞄準A(5073@f85)"},
	5038: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5038.mp3", "in_point": 0, "out_point": 0, "owner": 5073, "frames": [87], "usage": "crt1 2覺 第七翼動蓄力瞄準B(5073@f87)"},
	5072: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5072.mp3", "in_point": 0, "out_point": 0, "owner": 5073, "frames": [93], "usage": "crt1 2覺 第七翼動終結一擊(5073@f93)"},
	5304: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5304.mp3", "in_point": 11200, "out_point": 0, "owner": 5313, "frames": [58], "usage": "crt2 Weapon EX 滅魂之手抓取吸血(5313@f58 in=11200)"},
	5344: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5344.mp3", "in_point": 0, "out_point": 0, "owner": 5361, "frames": [217], "usage": "crt2 Master EX 血爆蓄勢A(5361@f217)"},
	5352: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5352.mp3", "in_point": 0, "out_point": 0, "owner": 5361, "frames": [219], "usage": "crt2 Master EX 血爆蓄勢B(5361@f219)"},
	5353: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5353.mp3", "in_point": 0, "out_point": 0, "owner": 5361, "frames": [241], "usage": "crt2 Master EX 血爆釋放A(5361@f241)"},
	5354: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5354.mp3", "in_point": 0, "out_point": 0, "owner": 5361, "frames": [243], "usage": "crt2 Master EX 血爆釋放B(5361@f243)"},
	5399: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5399.mp3", "in_point": 2100, "out_point": 18432, "owner": 5418, "frames": [77], "usage": "crt2 w5 空中連斬音效 (5418@f77 in=2100 out=18432)"},
	5788: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5788.mp3", "in_point": 0, "out_point": 0, "owner": 5789, "frames": [42], "usage": "crt3 2覺 萬劍歸宗二段啟動(5789@f42)"},
	5944: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5944.mp3", "in_point": 0, "out_point": 0, "owner": 6007, "frames": [58], "usage": "crt2 2覺 血魔弑天變身A(6007@f58)"},
	5945: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5945.mp3", "in_point": 0, "out_point": 0, "owner": 6007, "frames": [58], "usage": "crt2 2覺 血魔弑天變身B(6007@f58)"},
	5961: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5961.mp3", "in_point": 0, "out_point": 0, "owner": 6007, "frames": [73], "usage": "crt2 2覺 血魔弑天蓄力1階(6007@f73)"},
	5962: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5962.mp3", "in_point": 0, "out_point": 0, "owner": 6007, "frames": [84], "usage": "crt2 2覺 血魔弑天蓄力2階(6007@f84)"},
	5963: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5963.mp3", "in_point": 0, "out_point": 0, "owner": 6007, "frames": [98], "usage": "crt2 2覺 血魔弑天蓄力3階(6007@f98)"},
	5973: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5973.mp3", "in_point": 0, "out_point": 0, "owner": 6007, "frames": [112, 162, 212], "usage": "crt2 2覺 血魔弑天躍擊(6007@f112,162,212)"},
	5985: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_5985.mp3", "in_point": 0, "out_point": 0, "owner": 6007, "frames": [129, 179, 229], "usage": "crt2 2覺 血魔弑天血氣連斬(6007@f129,179,229)"},
	6004: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_6004.mp3", "in_point": 0, "out_point": 0, "owner": 6007, "frames": [141, 191, 241], "usage": "crt2 2覺 血魔弑天終結爆裂(6007@f141,191,241)"},
	6009: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_6009.mp3", "in_point": 0, "out_point": 0, "owner": 6010, "frames": [39], "usage": "crt0 Master EX 危險逼近指令(6010@f39)"},
	6087: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_6087.mp3", "in_point": 0, "out_point": 0, "owner": 6124, "frames": [149, 203], "usage": "crt3 Master EX 心劍起手/釋放(6124@f149,203) / 6088@f30"},
	6122: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_6122.mp3", "in_point": 0, "out_point": 0, "owner": 6124, "frames": [178, 204], "usage": "crt3 Master EX 心劍拔劍斬擊(6124@f178,204)"},
	6150: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_6150.mp3", "in_point": 0, "out_point": 0, "owner": 6155, "frames": [22], "usage": "crt3 2覺 萬劍歸宗召陣語音A(6155@f22)"},
	6153: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_6153.mp3", "in_point": 0, "out_point": 0, "owner": 6155, "frames": [23], "usage": "crt3 2覺 萬劍歸宗召陣劍鳴B(6155@f23)"},
	6154: {"group": "core43", "path": "res://assets/audio/ex_skills/sfx_6154.mp3", "in_point": 0, "out_point": 0, "owner": 6155, "frames": [52], "usage": "crt3 2覺 萬劍歸宗成陣釋放(6155@f52)"},
}

## Exact per-(sprite_id, frame) StartSound dispatch table including per-frame inPoint overrides.
const SPRITE_FRAME_CUES := {
	# crt0 Flying C4 (4777 embeds 4765@f17..20)
	"4777:18": [{"sound_id": 4762, "in_point": 2350}],
	"4777:19": [{"sound_id": 4763, "in_point": 3100}],
	"4777:20": [{"sound_id": 4764, "in_point": 0}],
	# crt0 Supernova cast (4668) & effect (1305 embedding 1301 at f10)
	"4668:26": [{"sound_id": 4658, "in_point": 0}, {"sound_id": 4659, "in_point": 0}],
	"4668:41": [{"sound_id": 4667, "in_point": 0}],
	"1305:11": [{"sound_id": 1286, "in_point": 0}],
	"1305:34": [{"sound_id": 1297, "in_point": 0}],
	"1305:93": [{"sound_id": 1300, "in_point": 0}],
	# crt0 Danger Close cast (6010) & strike (1142)
	"6010:39": [{"sound_id": 6009, "in_point": 0}],
	"1142:15": [{"sound_id": 1141, "in_point": 0}],
	# crt1 Ultimate Multi Headshot (5114)
	"5114:30": [{"sound_id": 4763, "in_point": 0}],
	"5114:49": [{"sound_id": 4763, "in_point": 3000}],
	"5114:54": [{"sound_id": 4762, "in_point": 0}],
	"5114:59": [{"sound_id": 4763, "in_point": 0}],
	"5114:64": [{"sound_id": 4763, "in_point": 3000}],
	"5114:69": [{"sound_id": 4762, "in_point": 0}],
	# crt1 Seventh Flow (5073)
	"5073:32": [{"sound_id": 4958, "in_point": 0}],
	"5073:44": [{"sound_id": 4990, "in_point": 0}],
	"5073:48": [{"sound_id": 5008, "in_point": 0}],
	"5073:53": [{"sound_id": 5014, "in_point": 0}],
	"5073:54": [{"sound_id": 5015, "in_point": 0}],
	"5073:55": [{"sound_id": 5015, "in_point": 0}],
	"5073:60": [{"sound_id": 5023, "in_point": 0}],
	"5073:62": [{"sound_id": 4990, "in_point": 0}],
	"5073:63": [{"sound_id": 5028, "in_point": 0}],
	"5073:66": [{"sound_id": 4990, "in_point": 0}],
	"5073:68": [{"sound_id": 5008, "in_point": 0}],
	"5073:71": [{"sound_id": 5014, "in_point": 0}],
	"5073:74": [{"sound_id": 5015, "in_point": 0}],
	"5073:77": [{"sound_id": 5036, "in_point": 0}],
	"5073:85": [{"sound_id": 5037, "in_point": 0}],
	"5073:87": [{"sound_id": 5038, "in_point": 0}],
	"5073:93": [{"sound_id": 5072, "in_point": 0}],
	# crt1 Fast Draw (4917 embeds 4900 at f23 -> f23/25/27)
	"4917:20": [{"sound_id": 4877, "in_point": 0}],
	"4917:23": [{"sound_id": 4893, "in_point": 0}],
	"4917:25": [{"sound_id": 4896, "in_point": 0}],
	"4917:27": [{"sound_id": 4899, "in_point": 0}],
	"4917:38": [{"sound_id": 4633, "in_point": 0}],
	"4917:46": [{"sound_id": 4633, "in_point": 0}],
	"4917:53": [{"sound_id": 4916, "in_point": 0}],
	"4917:54": [{"sound_id": 4633, "in_point": 0}],
	"4917:62": [{"sound_id": 4633, "in_point": 0}],
	# crt2 Blood Riven (6007)
	"6007:58": [{"sound_id": 5944, "in_point": 0}, {"sound_id": 5945, "in_point": 0}],
	"6007:73": [{"sound_id": 5961, "in_point": 0}],
	"6007:84": [{"sound_id": 5962, "in_point": 0}],
	"6007:98": [{"sound_id": 5963, "in_point": 0}],
	"6007:112": [{"sound_id": 5973, "in_point": 0}],
	"6007:129": [{"sound_id": 5985, "in_point": 0}],
	"6007:141": [{"sound_id": 6004, "in_point": 0}],
	"6007:162": [{"sound_id": 5973, "in_point": 0}],
	"6007:179": [{"sound_id": 5985, "in_point": 0}],
	"6007:191": [{"sound_id": 6004, "in_point": 0}],
	"6007:212": [{"sound_id": 5973, "in_point": 0}],
	"6007:229": [{"sound_id": 5985, "in_point": 0}],
	"6007:241": [{"sound_id": 6004, "in_point": 0}],
	# crt2 EX Soul Capture (5313) & Blood Boom (5361 + 860)
	"5313:58": [{"sound_id": 5304, "in_point": 11200}],
	"5361:217": [{"sound_id": 5344, "in_point": 0}],
	"5361:219": [{"sound_id": 5352, "in_point": 0}],
	"5361:241": [{"sound_id": 5353, "in_point": 0}],
	"5361:243": [{"sound_id": 5354, "in_point": 0}],
	"860:2": [{"sound_id": 859, "in_point": 0}],
	# crt3 Igi (6155 + 5789 + 5774 + 3988 + 534)
	"6155:22": [{"sound_id": 6150, "in_point": 0}],
	"6155:23": [{"sound_id": 6153, "in_point": 0}],
	"6155:52": [{"sound_id": 6154, "in_point": 0}],
	"5774:3": [{"sound_id": 5767, "in_point": 0}],
	"3988:2": [{"sound_id": 3987, "in_point": 0}],
	"5789:42": [{"sound_id": 5788, "in_point": 0}],
	"534:33": [{"sound_id": 438, "in_point": 0}],
	"534:80": [{"sound_id": 438, "in_point": 0}],
	"534:137": [{"sound_id": 489, "in_point": 0}],
	"534:141": [{"sound_id": 489, "in_point": 0}],
	"534:146": [{"sound_id": 489, "in_point": 0}],
	"534:162": [{"sound_id": 500, "in_point": 0}],
	"534:182": [{"sound_id": 522, "in_point": 0}],
	# crt3 Heart Slayer (6124 + 3984)
	"6124:149": [{"sound_id": 6087, "in_point": 0}],
	"6124:178": [{"sound_id": 6122, "in_point": 0}],
	"6124:203": [{"sound_id": 6087, "in_point": 0}],
	"6124:204": [{"sound_id": 6122, "in_point": 0}],
	"3984:8": [{"sound_id": 3980, "in_point": 0}],
	"3984:11": [{"sound_id": 3980, "in_point": 0}],
	"3984:14": [{"sound_id": 3980, "in_point": 0}],
	"3984:17": [{"sound_id": 3980, "in_point": 0}],
	"3984:20": [{"sound_id": 3980, "in_point": 0}],
	"3984:23": [{"sound_id": 3980, "in_point": 0}],
	"3984:26": [{"sound_id": 3980, "in_point": 0}],
	# Base combat / status / HUD audited triggers (remaining 11 sounds)
	"691:1": [{"sound_id": 688, "in_point": 3300}],
	"4648:27": [{"sound_id": 688, "in_point": 0}],
	"4797:2": [{"sound_id": 688, "in_point": 0}],
	"766:2": [{"sound_id": 765, "in_point": 0}],
	"1310:2": [{"sound_id": 1309, "in_point": 0}],
	"4118:2": [{"sound_id": 4116, "in_point": 0}],
	"4133:5": [{"sound_id": 4132, "in_point": 0}],
	"4136:4": [{"sound_id": 4135, "in_point": 0}],
	"4491:2": [{"sound_id": 4481, "in_point": 0}],
	"4491:3": [{"sound_id": 4488, "in_point": 0}],
	"4549:2": [{"sound_id": 4548, "in_point": 0}],
	"4560:2": [{"sound_id": 4559, "in_point": 0}],
	"5418:77": [{"sound_id": 5399, "in_point": 2100}],
}

## High-level event key -> (sprite_id, frame) mapping for crt0..3 base skills, status, and HUD hooks.
const BASE_COMBAT_EVENTS := {
	"crt0_w5_frost": {"sprite_id": 691, "frame": 1, "sound_id": 688, "in_point": 3300, "trigger": "crt_0 w5 冰錐(691@f1) 或 4648@f27 / 4797@f2"},
	"enemy_freeze_shatter": {"sprite_id": 766, "frame": 2, "sound_id": 765, "in_point": 0, "trigger": "凍結狀態碎冰/觸發 (768 빙결 -> 766@f2)"},
	"miss_stuck": {"sprite_id": 1310, "frame": 2, "sound_id": 1309, "in_point": 0, "trigger": "攻擊閃避/未命中彈字 (1310 스턱@f2)"},
	"hud_item_acquire": {"sprite_id": 4118, "frame": 2, "sound_id": 4116, "in_point": 0, "trigger": "HUD 道具/武器拾取提示 (4118@f2)"},
	"crt1_h_voice": {"sprite_id": 4133, "frame": 5, "sound_id": 4132, "in_point": 0, "trigger": "crt_1 H 技能語音 (4133@f5)"},
	"crt1_w_voice": {"sprite_id": 4136, "frame": 4, "sound_id": 4135, "in_point": 0, "trigger": "crt_1 W 技能語音 (4136@f4)"},
	"crt0_black_rose_summon": {"sprite_id": 4491, "frame": 2, "sound_id": 4481, "in_point": 0, "trigger": "crt_0 1覺黑玫瑰召喚 (4491@f2)"},
	"crt0_black_rose_focus": {"sprite_id": 4491, "frame": 3, "sound_id": 4488, "in_point": 0, "trigger": "crt_0 1覺黑玫瑰集火 (4491@f3)"},
	"crt0_fire_bullet_buff": {"sprite_id": 4549, "frame": 2, "sound_id": 4548, "in_point": 0, "trigger": "crt_0 爆炎彈開啟 (4549@f2)"},
	"crt0_silver_bullet_buff": {"sprite_id": 4560, "frame": 2, "sound_id": 4559, "in_point": 0, "trigger": "crt_0 銀彈開啟 (4560@f2)"},
	"crt2_w5_air_slash": {"sprite_id": 5418, "frame": 77, "sound_id": 5399, "in_point": 2100, "trigger": "crt_2 w5 空中連斬強化 (5418@f77 in=2100 out=18432)"},
}

## 1:1 audit of crt_0..3 base & EX hurt/interrupt boundaries (derived from DefineSprite_6732 몸빵 placements).
const HURT_INTERRUPT_AUDIT := {
	"crt_0": {
		"allowed_cancel_parent_frames": [1, 2, 3, 4, 7, 8, 9, 10, 16],
		"interruptible_ex_skills": {
			"crt0_flying_c4_throw": {"sprite": 4777, "frames": [17, 27], "hurt_body": 4547, "invincible": false},
			"crt0_m61_cast": {"sprite": 6010, "frames": [11, 20], "hurt_body": 4547, "invincible": false},
		},
		"invincible_ex_skills": {
			"crt0_flying_c4_detonate": {"sprite": 4779, "frames": [1, 21], "mechanism": "no_hurt_body_on_parent_f22"},
			"crt0_supernova": {"sprite": 4668, "frames": [18, 54], "mechanism": "hurt_body_gotoAndStop_2"},
			"crt0_danger_close": {"sprite": 6010, "frames": [31, 49], "mechanism": "hurt_body_gotoAndStop_2"},
		},
	},
	"crt_1": {
		"allowed_cancel_parent_frames": [30, 31, 32, 33, 35, 37, 38, 39, 40, 41, 46],
		"interruptible_ex_skills": {},
		"invincible_ex_skills": {
			"crt1_ultimate_multi_hs": {"sprite": 5114, "frames": [24, 105], "mechanism": "no_hurt_body_on_parent_f50"},
			"crt1_seventh_flow": {"sprite": 5073, "frames": [28, 109], "mechanism": "hurt_body_gotoAndStop_2"},
			"crt1_ex_air_raid": {"sprite": 4954, "frames": [32, 70], "mechanism": "no_hurt_body_on_parent_f47"},
			"crt1_fast_draw": {"sprite": 4917, "frames": [18, 65], "mechanism": "hurt_body_gotoAndStop_2"},
		},
	},
	"crt_2": {
		"allowed_cancel_parent_frames": [64, 65, 66, 67, 69, 70, 71, 84, 85, 86, 87],
		"interruptible_ex_skills": {},
		"invincible_ex_skills": {
			"crt2_burst_fury": {"sprite": 5361, "frames": [82, 213], "mechanism": "no_hurt_body_on_parent_f82"},
			"crt2_blood_riven": {"sprite": 6007, "frames": [56, 260], "mechanism": "no_hurt_body_on_parent_f112"},
			"crt2_ex_soul_capture": {"sprite": 5313, "frames": [41, 92], "mechanism": "no_hurt_body_on_parent_f80"},
			"crt2_blood_boom": {"sprite": 5361, "frames": [215, 257], "mechanism": "no_hurt_body_on_parent_f82"},
		},
	},
	"crt_3": {
		"allowed_cancel_parent_frames": [101, 102, 103, 106, 107, 108, 117, 118, 119],
		"interruptible_ex_skills": {
			"crt3_extreme_draw": {"sprite": 6333, "vulnerable_frames": [[1, 15], [25, 79]], "invincible_frames": [[16, 24]], "hurt_body": 6334},
			"crt3_w3_sword_wave": {"sprite": 6124, "frames": [59, 89], "hurt_body": 6125, "invincible": false},
		},
		"invincible_ex_skills": {
			"crt3_igi": {"sprite": 6155, "frames": [20, 67], "mechanism": "hurt_body_gotoAndStop_2"},
			"crt3_charge_burst": {"sprite": 6328, "frames": [1, 54], "mechanism": "no_hurt_body_on_parent_f142"},
			"crt3_heart_slayer": {"sprite": 6124, "frames": [148, 228], "mechanism": "no_hurt_body_on_parent_f126"},
		},
	},
}

var _stream_cache: Dictionary = {}
var _played_history: Array[Dictionary] = []


func get_all_sound_ids() -> PackedInt32Array:
	var ids := PackedInt32Array()
	var keys := SOUNDS.keys()
	keys.sort()
	for k: Variant in keys:
		ids.append(int(k))
	return ids


func get_sound_entry(sound_id: int) -> Dictionary:
	return SOUNDS.get(sound_id, {})


func get_stream(sound_id: int) -> AudioStream:
	if _stream_cache.has(sound_id):
		return _stream_cache[sound_id] as AudioStream
	var entry: Dictionary = SOUNDS.get(sound_id, {})
	if entry.is_empty():
		return null
	var path := str(entry.path)
	if not ResourceLoader.exists(path, "AudioStream"):
		return null
	var stream := ResourceLoader.load(path, "AudioStream") as AudioStream
	if stream == null:
		return null
	var copy := stream.duplicate() as AudioStream
	if copy is AudioStreamMP3:
		(copy as AudioStreamMP3).loop = false
	_stream_cache[sound_id] = copy
	return copy


func play_sound_id(audio_director: Node, sound_id: int, in_point_samples: int = -1) -> bool:
	if audio_director == null or not SOUNDS.has(sound_id):
		return false
	var stream := get_stream(sound_id)
	if stream == null:
		return false
	var entry: Dictionary = SOUNDS[sound_id]
	var samples: int = int(entry.in_point) if in_point_samples < 0 else in_point_samples
	var offset_sec: float = maxf(0.0, float(samples) / SAMPLE_RATE)
	var duration: float = stream.get_length()
	if duration <= 0.0:
		return false
	if offset_sec >= duration:
		offset_sec = maxf(0.0, duration - 0.02)
	var alias := "ex_sfx_%d" % sound_id
	var ok: bool = audio_director.play_stream(stream, offset_sec, alias)
	if ok:
		_played_history.append({"sound_id": sound_id, "alias": alias, "offset_sec": offset_sec})
	return ok


func play_for_sprite_frame(audio_director: Node, sprite_id: int, frame: int) -> Array[int]:
	var key := "%d:%d" % [sprite_id, frame]
	var cues: Array = SPRITE_FRAME_CUES.get(key, [])
	var fired: Array[int] = []
	for cue: Dictionary in cues:
		var sid := int(cue.sound_id)
		var inp := int(cue.get("in_point", 0))
		if play_sound_id(audio_director, sid, inp):
			fired.append(sid)
	return fired


func play_base_combat_event(audio_director: Node, event_key: String) -> Array[int]:
	if not BASE_COMBAT_EVENTS.has(event_key):
		return []
	var ev: Dictionary = BASE_COMBAT_EVENTS[event_key]
	var sid := int(ev.sound_id)
	var inp := int(ev.get("in_point", 0))
	if play_sound_id(audio_director, sid, inp):
		return [sid]
	return []


func get_base_combat_audio_triggers() -> Dictionary:
	return BASE_COMBAT_EVENTS.duplicate(true)


func get_hurt_interrupt_audit() -> Dictionary:
	return HURT_INTERRUPT_AUDIT.duplicate(true)


func get_played_history() -> Array[Dictionary]:
	return _played_history.duplicate(true)


func clear_history() -> void:
	_played_history.clear()
