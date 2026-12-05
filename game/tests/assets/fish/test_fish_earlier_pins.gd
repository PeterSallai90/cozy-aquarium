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
