extends GdUnitTestSuite
## #179 AC 23 (branch A) and AC 31 (auto half; owner: technical-artist): the files of the three
## earlier species (.glb, mask, .import files, material, wrapper scene) are byte-identical to
## develop, pinned by SHA-256, so a shared generator change or an atlas change cannot alter them
## unnoticed. A failure names the file (and with it the species). The script half of AC 31 is
## tools/blender/test_generate_fish_species.py.

const Table := preload("res://tests/helpers/fish_species_table.gd")

## SHA-256 of the files of the three earlier species on develop (cc7155b). #179 changes none of
## them (AC 23 branch A, AC 31, plan section 7 "must not change").
const EARLIER_HASHES: Dictionary[String, String] = {
	"res://assets/fish/neon_tetra.glb":
	"c4074e9f5254b7f5aee9c501073d8e4d15aeaea31fd56fb71b863377729eaf1d",
	"res://assets/fish/angelfish.glb":
	"4c92be2e531b61155ec577f1782117e1cf5beea75d81f85eb03b561331a52a40",
	"res://assets/fish/bronze_corydoras.glb":
	"302f8d7c37d676c94b52e4182c8893fc11e4af72eae210164b239453c95ea45f",
	"res://assets/fish/neon_tetra_mask.png":
	"7326f326b7bbe559d31f849e9bdbfe56d2d034de0504a3095bc79f4511a39c6d",
	"res://assets/fish/angelfish_mask.png":
	"ea240ac3006e42ceaacb7bcd9312e83df00657fe2bbfcc8e4782d20abba6f9d2",
	"res://assets/fish/bronze_corydoras_mask.png":
	"f4bf6abc7daca925c0f1023499f422dc0597f26026bd704dfa2f78077953207a",
	"res://assets/fish/neon_tetra.glb.import":
	"26f09a3794fa02e404722016cf240e468462e3d4691d61c5171927c7d650778c",
	"res://assets/fish/angelfish.glb.import":
	"33ce15b3c16e3c9dce4884c0d35423d05a3cc2065a9faba299969cf070d2d0c3",
	"res://assets/fish/bronze_corydoras.glb.import":
	"d35f31be8edfba51d364afbaa0718bd5ee17ba0265bb8e970a97cf723871dfc1",
	"res://assets/fish/neon_tetra_mask.png.import":
	"5e53ac60ee5d888ae4039b27a62f47ac9f77efb2ba77212f9589f3572a41e833",
	"res://assets/fish/angelfish_mask.png.import":
	"c5738180fd72d25726f4341b964d77c8f6766eca9434ea61e47800e37d7ed9e4",
	"res://assets/fish/bronze_corydoras_mask.png.import":
	"34aa72f6b5bfa17617bdbbce5b6dccec4e67b592582e325fc426298ab8711f0e",
	"res://assets/fish/materials/neon_tetra.tres":
	"f811e8a2622ae0f8d712ac4346ed3c28da7859b9962b9644ccdd0d0e75aa48c0",
	"res://assets/fish/materials/angelfish.tres":
	"e0ff7237d07b30104e6062d492ffa4e4b61831d1b71f8ddff07804347d7b9171",
	"res://assets/fish/materials/bronze_corydoras.tres":
	"d42c1ba0ac1b029c6b0e5fa14e37c72be38661f13497cfd6c81e83fd0ea7873f",
	"res://assets/fish/scenes/neon_tetra.tscn":
	"92b8e72f20988f051c789a14c9aea363f79cb7f014f067a3614723cb7cb57761",
	"res://assets/fish/scenes/angelfish.tscn":
	"cb8ddd00f118060b4a0c68d8a107a3269d52d8b7055a5fc0dd65263963832d67",
	"res://assets/fish/scenes/bronze_corydoras.tscn":
	"3c308cd29c761aea80f3ddabad407d42c684d4edad163ffa318d4ca100ee720c",
}

## SHA-256 of the files of the four B29a species on develop (67c1115, #179 merged): #180 changes
## none of them (AC 25, plan section 7 "must not change").
const BATCH1_HASHES: Dictionary[String, String] = {
	"res://assets/fish/guppy.glb":
	"b2504588932af08f19164da700152c40d4a59bb01106a71e63f877ba2d7f3102",
	"res://assets/fish/guppy_mask.png":
	"104d0ebecfe7e748770d335cc1fc6ef8f48eeda2cf14b5b89b11ab7a528ce82b",
	"res://assets/fish/guppy.glb.import":
	"3c5f321725f7d3227aa87e0b9d2f1d2a035650375c6bd8ba93658197a3ab09cd",
	"res://assets/fish/guppy_mask.png.import":
	"8068395595ee263f76cc022a3a6217c56f3def4841509d0c3e94710c0738c582",
	"res://assets/fish/materials/guppy.tres":
	"28ebfc4fc477c8fab689e3884a7d0eab356ea7effabbe7ebc0dc461f51527a07",
	"res://assets/fish/scenes/guppy.tscn":
	"e34718060c6940ad5611d2e0340232054033d36df5ba6e9ac2c813ac244bef2a",
	"res://assets/fish/betta.glb":
	"bb37f7e6de8f4675cc4febbe07a4f2127ef8bfd794efa9910de5927d6583fa62",
	"res://assets/fish/betta_mask.png":
	"949b39477f5981e24978651f9f377b99d655291154f4c56cec01f0c16d3543fc",
	"res://assets/fish/betta.glb.import":
	"3e85c97e41f8025c621ed4e1a08e52169990bef22fc1a8427f0c808afdd55ff1",
	"res://assets/fish/betta_mask.png.import":
	"331bbb76f725c0f602f0da6d2beee10d071f32193b05df869169233f623dafeb",
	"res://assets/fish/materials/betta.tres":
	"36a5716f416ec9f3c7637466edd8481dba5157d850c5a893e6cfb48a293438e7",
	"res://assets/fish/scenes/betta.tscn":
	"e0503911ff5c00ec7b4aa350190268e059a0e8cc692eb32c85f177a992acc0c1",
	"res://assets/fish/discus.glb":
	"5d3057dff1f405bea163d8c3fc3b3553b4ee74f287ff617df9d853ed0a0201f3",
	"res://assets/fish/discus_mask.png":
	"f8ed994b1f2c8886a8a73b8a1da3f42ee87108ab1a26d7d061d5b738f49804bd",
	"res://assets/fish/discus.glb.import":
	"0a20fcf27dbe1f9ddcd6915e345d89694b1c853ff201290c20afe48942eb234d",
	"res://assets/fish/discus_mask.png.import":
	"2a2168615819d7fe7426a6750406ec5a3f10d3e802e935f814dfa3dd3061144d",
	"res://assets/fish/materials/discus.tres":
	"82e6f0bd5a50805404c0cbb30496ffa288f144cf5d42be7fd46230682615d0a7",
	"res://assets/fish/scenes/discus.tscn":
	"29a8ec6ad2d8f240e3eba5b278c975b5187cb0da8badb7cead312848fe4e8d11",
	"res://assets/fish/kuhli_loach.glb":
	"ebfda94a7fab2a6a64d79ac564da96367daf56afb13356e46311184ae410c18a",
	"res://assets/fish/kuhli_loach_mask.png":
	"68af63b4f5e3992b800054eff1789820838aba092436b2ab786ce8f122f60cc1",
	"res://assets/fish/kuhli_loach.glb.import":
	"7c2eb9f971f4480d2bf552f6baa5f146099513cea9ff1dee06e736a9e569e761",
	"res://assets/fish/kuhli_loach_mask.png.import":
	"5f93bb0dc460ec7a60db1c15c48d8d5cbdfb73e6f8c4d305ce91d5f455e10c7c",
	"res://assets/fish/materials/kuhli_loach.tres":
	"b8f9c22df8f0ecfa1b9b9131ac85d4484cf3addc12d90f757cc2c48c1e969844",
	"res://assets/fish/scenes/kuhli_loach.tscn":
	"4238dfeefa2eb5df7a343821df06660d51392b9816791135719cb4b1d7d9665f",
}

## SHA-256 of the files of the four B29b species on develop (2cfba5f, #180 merged): #181 changes
## none of them (ADR 0013 rule 14, plan section 4 and section 7 "must not change"). Generated by a
## throw-away script from the develop files, not typed by hand.
const BATCH2_HASHES: Dictionary[String, String] = {
	"res://assets/fish/zebra_danio.glb":
	"f3b66ea2fcc191e5028bed36c686a3303deaead35550fe08d1415966f26bdd08",
	"res://assets/fish/zebra_danio_mask.png":
	"00a4c53a00f34973db903e9918dcf349f98d89a678b9fd8cbdd58f140101683b",
	"res://assets/fish/zebra_danio.glb.import":
	"9932a8854c90ac67dfe9ea590ae41df73afb5439597a05c4e23099d240e32415",
	"res://assets/fish/zebra_danio_mask.png.import":
	"b57e6f9fea19d96249d6fea7822746e030f8dade9433151c5a8298af38fd44a5",
	"res://assets/fish/materials/zebra_danio.tres":
	"bd3a8429109b6d74ce32ef3818b251c5e5d3fc6eb3668c36e1e902d68d31d534",
	"res://assets/fish/scenes/zebra_danio.tscn":
	"37ff35bc2cb321b4eabd8ea96f7528477cc6ad5884c16484ff7d3a8dbc23f46f",
	"res://assets/fish/harlequin_rasbora.glb":
	"01611ba40c502ae3784a62ff4edd0deb2b536c867cea34d64d92d65019a017cb",
	"res://assets/fish/harlequin_rasbora_mask.png":
	"def24a1e15376edaa8669a16bc3c3d447f0b521f8f2377c55e3ffca8f76cbbf3",
	"res://assets/fish/harlequin_rasbora.glb.import":
	"caf193ce39972bfc721110b54de5f1a8113a60b2d9e7a12a65ad1c85ceebdd43",
	"res://assets/fish/harlequin_rasbora_mask.png.import":
	"21acd4640f9a96c8893d9534f13a9b51e1ea0c07c079912428532640f0721c8b",
	"res://assets/fish/materials/harlequin_rasbora.tres":
	"3167ab785335ca42da77695b527220f274f8c67cff39cd94c79ad2807ea451b7",
	"res://assets/fish/scenes/harlequin_rasbora.tscn":
	"a2084c20c67bad97e26ab95e4819f1d00cf7912bee5a919dd75e15a4fb1618f8",
	"res://assets/fish/rummy_nose_tetra.glb":
	"8dd62f2b56b54c21eea1f52725f3aa1d44ed12bd316a87e9e0b64e35da4b4f61",
	"res://assets/fish/rummy_nose_tetra_mask.png":
	"6dff06e008e1b3fbc27f5895de523d89f4e93c2cbf553b4088a1c386f66db51f",
	"res://assets/fish/rummy_nose_tetra.glb.import":
	"7d0610da2c76b3f9ecb645c9a0a81ba5d9e62e53c8d4ef4b9d9de2c3a4c776b8",
	"res://assets/fish/rummy_nose_tetra_mask.png.import":
	"a08c0c81d163421b7f491e8c2634b40d7b2b33ca77493bcc6a36d1482c0f0de2",
	"res://assets/fish/materials/rummy_nose_tetra.tres":
	"491d332b70f49c203745757a7d4080aaa92b81e0677e530ada5e0150c45b1028",
	"res://assets/fish/scenes/rummy_nose_tetra.tscn":
	"81aa9042cc6fce125d9644c9c060bc8de4e4bd73078b1736cbec54eaf6e3479c",
	"res://assets/fish/cherry_barb.glb":
	"c309f1a8934050d10207dfa5b886aa3ea44d452d832fda32dc93e83f37b56b05",
	"res://assets/fish/cherry_barb_mask.png":
	"4c56f9bb3c6d680edea45a0f9ae574199ad4ab4c404bf1474078afaa9034835c",
	"res://assets/fish/cherry_barb.glb.import":
	"2578a09bb44624e8f57fde368a4e0fded852165f819debd105b3e21e5f28893c",
	"res://assets/fish/cherry_barb_mask.png.import":
	"b322ad177e81f17bd9793c4b2a4ae4ee68340741688329b0fef3cadcbf6bca65",
	"res://assets/fish/materials/cherry_barb.tres":
	"35872471b9e4d1862905c811306297f9086b84167d68c85e7ce5d9da8eef6c38",
	"res://assets/fish/scenes/cherry_barb.tscn":
	"5dc96b9afebaad623e1f9f5ca1f0ab2cd4634ebe2a4a7668f879316359cadef3",
}


func test_ac23_ac31_the_files_of_the_three_earlier_species_are_byte_identical_to_develop() -> void:
	for path: String in EARLIER_HASHES:
		(
			assert_str(FileAccess.get_sha256(path))
			. override_failure_message(
				"%s changed: an earlier species must stay as on develop" % path
			)
			. is_equal(EARLIER_HASHES[path])
		)


func test_ac23_every_earlier_species_of_the_table_is_pinned() -> void:
	for id: StringName in Table.EARLIER:
		var paths: Array[String] = [
			"res://assets/fish/%s.glb" % id,
			"res://assets/fish/%s_mask.png" % id,
			"res://assets/fish/%s.glb.import" % id,
			"res://assets/fish/%s_mask.png.import" % id,
		]
		for path: String in paths:
			(
				assert_bool(EARLIER_HASHES.has(path))
				. override_failure_message("%s is not pinned" % path)
				. is_true()
			)


func test_180_ac25_the_files_of_the_four_b29a_species_are_byte_identical_to_develop() -> void:
	for path: String in BATCH1_HASHES:
		(
			assert_str(FileAccess.get_sha256(path))
			. override_failure_message("%s changed: a B29a species must stay as on develop" % path)
			. is_equal(BATCH1_HASHES[path])
		)


func test_180_ac25_every_b29a_species_of_the_table_is_pinned() -> void:
	assert_int(Table.BATCH1.size()).is_equal(4)
	for id: StringName in Table.BATCH1:
		var paths: Array[String] = [
			"res://assets/fish/%s.glb" % id,
			"res://assets/fish/%s_mask.png" % id,
			"res://assets/fish/%s.glb.import" % id,
			"res://assets/fish/%s_mask.png.import" % id,
			"res://assets/fish/materials/%s.tres" % id,
			"res://assets/fish/scenes/%s.tscn" % id,
		]
		for path: String in paths:
			(
				assert_bool(BATCH1_HASHES.has(path))
				. override_failure_message("%s is not pinned" % path)
				. is_true()
			)


func test_180_ac25_seven_earlier_species_are_pinned_in_all() -> void:
	var species: Dictionary = {}
	for path: String in EARLIER_HASHES:
		species[path.get_file().get_slice(".", 0).trim_suffix("_mask")] = true
	for path: String in BATCH1_HASHES:
		species[path.get_file().get_slice(".", 0).trim_suffix("_mask")] = true
	(
		assert_int(species.size())
		. override_failure_message("pinned species: %s" % [species.keys()])
		. is_equal(7)
	)


func test_181_ac27_the_files_of_the_four_b29b_species_are_byte_identical_to_develop() -> void:
	for path: String in BATCH2_HASHES:
		(
			assert_str(FileAccess.get_sha256(path))
			. override_failure_message("%s changed: a B29b species must stay as on develop" % path)
			. is_equal(BATCH2_HASHES[path])
		)


func test_181_ac27_every_b29b_species_of_the_table_is_pinned() -> void:
	assert_int(Table.BATCH2.size()).is_equal(4)
	for id: StringName in Table.BATCH2:
		var paths: Array[String] = [
			"res://assets/fish/%s.glb" % id,
			"res://assets/fish/%s_mask.png" % id,
			"res://assets/fish/%s.glb.import" % id,
			"res://assets/fish/%s_mask.png.import" % id,
			"res://assets/fish/materials/%s.tres" % id,
			"res://assets/fish/scenes/%s.tscn" % id,
		]
		for path: String in paths:
			(
				assert_bool(BATCH2_HASHES.has(path))
				. override_failure_message("%s is not pinned" % path)
				. is_true()
			)


func test_181_ac27_eleven_earlier_species_are_pinned_in_all() -> void:
	var species: Dictionary = {}
	for table: Dictionary[String, String] in [EARLIER_HASHES, BATCH1_HASHES, BATCH2_HASHES]:
		for path: String in table:
			species[path.get_file().get_slice(".", 0).trim_suffix("_mask")] = true
	(
		assert_int(species.size())
		. override_failure_message("pinned species: %s" % [species.keys()])
		. is_equal(11)
	)
