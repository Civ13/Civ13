// Engineered crop traits (docs/genetics-plan.md phase 6): bits of gene_flags
// on seed, crops and hydroponics trays. Shared by crop_genetics.dm and gene_lab.dm.
#define GM_BT 1 // pest toxin: mice and blight never take the crop
#define GM_HERBICIDE 2 // survives broad-spectrum herbicide
#define GM_DROUGHT 4 // loses water as if bred to hardiness 5
#define GM_COLD 8 // grows in one more, colder biome
#define GM_VITAMIN 16 // its produce counts towards vitamins
#define GM_ALL_CROP_FLAGS 31
