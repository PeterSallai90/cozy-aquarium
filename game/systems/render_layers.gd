class_name RenderLayers
extends RefCounted
## The render layers the game gives a meaning to (ADR 0018 rule 21).

## Layer 20: editing aids (placement ghost, fish name labels). The game camera draws it and the
## picture camera of the saves leaves it out. item_selection_glow.gdshader hard-codes the same bit.
const EDITING_AIDS: int = 1 << 19
