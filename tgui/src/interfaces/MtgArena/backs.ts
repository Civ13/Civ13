/**
 * The backs of cards, drawn here as pictures. Which of them a player has, and
 * how they are unlocked, is in config/looks.php of DiscordPHP-MTGPocket.
 *
 * Every back keeps to soft shades that lie close together, without checks,
 * stripes or rows of thin lines: a table shows many of them at once.
 */
type Back = {
  /** The color in the middle of the card, and the one at its edge. */
  ground: [string, string];
  /** The line around the picture. */
  line: string;
  /** Shades that the picture uses, from top to bottom, by name. */
  shades?: Record<string, string[]>;
  picture: string;
};

/** Where a shade is used in a picture. */
const shade = (name: string) => `url(#${name})`;
const dot = (x: number, y: number, r: number, fill: string, opacity = 1) => `<circle cx="${x}" cy="${y}" r="${r}" fill="${fill}" opacity="${opacity}"/>`;
const shape = (d: string, fill: string, more = '') => `<path d="${d}" fill="${fill}" ${more}/>`;
const line = (d: string, stroke: string, width: number, more = '') => `<path d="${d}" fill="none" stroke="${stroke}" stroke-width="${width}" stroke-linecap="round" stroke-linejoin="round" ${more}/>`;
const turned = (inner: string, degrees: number, x = 63, y = 88) => `<g transform="rotate(${degrees} ${x} ${y})">${inner}</g>`;
/** The same thing again on the right side. */
const mirrored = (inner: string) => `${inner}<g transform="matrix(-1 0 0 1 126 0)">${inner}</g>`;
/** The same shape several times around the middle. */
const around = (count: number, draw: (at: number) => string, x = 63, y = 88) => Array.from({ length: count }, (_, at) => turned(draw(at), at * 360 / count, x, y)).join('');

const GOLD = '#d2ab63';
const FIVE = ['#e6dcbb', '#5b93c4', '#6d5c7c', '#c4604a', '#5a9a66'];

const leaf = (x: number, y: number, degrees: number, fill: string) =>
  turned(shape(`M${x} ${y} C${x - 5} ${y - 5} ${x - 5} ${y - 12} ${x} ${y - 17} C${x + 5} ${y - 12} ${x + 5} ${y - 5} ${x} ${y}Z`, fill), degrees, x, y);
/** One half of a wreath: leaves in pairs along an arc, from its foot to its tip. */
const branch = Array.from({ length: 8 }, (_, at) => {
  const angle = (106 + at * 18) * Math.PI / 180;
  const [x, y] = [63 + 33 * Math.cos(angle), 90 + 33 * Math.sin(angle)].map(Math.round);
  const along = 196 + at * 18;
  return leaf(x, y, along - 32, '#8aa866') + leaf(x, y, along + 38, '#6f9058');
}).join('');

const feathers = (count: number, from: number, to: number, length: number, fill: string) => Array.from({ length: count }, (_, at) => {
  const degrees = from + (to - from) * at / (count - 1);
  return turned(shape(`M60 98 C53 ${96 - length * 0.4} 53 ${98 - length * 0.85} 60 ${98 - length} C66 ${98 - length * 0.8} 65 ${98 - length * 0.35} 60 98Z`, fill), degrees, 60, 98);
}).join('');

const sword = shape('M59 36 L63 27 L67 36 V115 H59Z', '#c3cad0') + shape('M63 27 L67 36 V115 H63Z', '#a9b2ba')
  + `<rect x="48" y="114" width="30" height="5.6" rx="2.8" fill="${GOLD}"/><rect x="59.8" y="119" width="6.4" height="19" rx="2" fill="#6a4630"/>` + dot(63, 141, 5, GOLD);

const BACKS: Record<string, Back> = {
  gems: {
    ground: ['#6b4a2c', '#2e1f13'],
    line: '#a9824c',
    picture: dot(63, 88, 47, '#3a2817', 0.55) + `<circle cx="63" cy="88" r="47" fill="none" stroke="${GOLD}" stroke-width="2" opacity="0.7"/>`
      + turned(around(5, () => shape('M63 78 C57 70 57 62 63 54 C69 62 69 70 63 78Z', '#8a6a3c', 'opacity="0.8"')), 36)
      + around(5, at => shape('M63 80 C50 70 50 57 63 46 C76 57 76 70 63 80Z', FIVE[at]) + shape('M63 76 C54 69 54 58 63 50 C63 59 63 68 63 76Z', '#ffffff', 'opacity="0.16"'))
      + dot(63, 88, 6.4, GOLD) + dot(61.4, 86.2, 2.2, '#f3dda6'),
  },
  goblin: {
    ground: ['#6a5a34', '#2a2314'],
    line: '#a8904e',
    picture: dot(63, 92, 44, '#453a20', 0.6)
      + mirrored(shape('M44 88 C30 84 18 72 13 58 C28 60 42 66 50 76Z', '#7c9a4c') + shape('M42 83 C32 79 24 71 20 64 C30 67 38 71 45 78Z', '#5f7a3c'))
      + shape('M63 58 C82 58 90 72 88 88 C87 106 76 124 63 126 C50 124 39 106 38 88 C36 72 44 58 63 58Z', '#8aaa54')
      + shape('M63 58 C82 58 90 72 88 88 C87 106 76 124 63 126 C72 112 74 78 63 58Z', '#7c9a4c')
      + shape('M46 104 C56 110 70 110 80 104 C78 115 71 119 63 119 C55 119 48 115 46 104Z', '#3a2a1e')
      + mirrored(shape('M50 106 L53 113 L56.5 107.8Z', '#e8dfbd') + shape('M58 118.4 L60.5 112.5 L63 119Z', '#e8dfbd')
        + shape('M43 84 C47 78 55 79 58 86 C54 91 46 91 43 84Z', '#ecd278') + dot(51.5, 85.4, 2.3, '#33281a') + line('M41 80 C47 74 54 76 59 82', '#546e34', 3))
      + shape('M58 90 C58 84 68 84 68 90 C73 97 69 101 63 101 C57 101 53 97 58 90Z', '#94b45e'),
  },
  swords: {
    ground: ['#6d3a3c', '#2a1618'],
    line: '#a8796a',
    picture: dot(63, 88, 36, '#8d5a48') + `<circle cx="63" cy="88" r="36" fill="none" stroke="${GOLD}" stroke-width="3" opacity="0.8"/>` + dot(63, 88, 25, '#7c4a40')
      + turned(sword, 36) + turned(sword, -36) + dot(63, 88, 7, GOLD) + dot(61.2, 86, 2.4, '#f0d9a0'),
  },
  dragon: {
    ground: ['#3b5a5e', '#13232a'],
    line: '#7d9b92',
    shades: { hoard: ['#caa256', '#8a6a34'] },
    picture: '<g transform="translate(0 -14)">' + shape('M12 150 C20 134 38 126 63 126 C90 126 108 135 114 150 C100 158 28 158 12 150Z', shade('hoard'))
      + [[28, 146], [44, 150], [80, 151], [98, 145], [62, 148]].map(([x, y]) => `<ellipse cx="${x}" cy="${y}" rx="5" ry="2.6" fill="#dcb970"/>`).join('')
      + shape('M46 78 L50 68 L55 75Z M57 72 L63 62 L67 71Z M70 71 L78 63 L80 74Z M84 77 L93 72 L91 83Z M93 88 L102 87 L97 96Z', '#8c3b30')
      + shape('M34 122 C30 92 48 72 70 71 C94 71 108 92 102 114 C99 128 88 134 76 134 H48 C40 134 35 130 34 122Z', '#b25542')
      + shape('M50 128 C46 108 58 96 74 97 C88 98 94 110 88 122 C84 130 56 134 50 128Z', '#c87358', 'opacity="0.55"')
      + shape('M58 100 C60 80 84 68 106 78 C99 82 97 90 98 98 C91 94 85 97 83 105 C76 100 70 101 67 109 C62 108 59 105 58 100Z', '#94443a')
      + shape('M101 112 C112 122 106 142 82 142 C66 142 58 138 50 140 C60 131 72 134 82 133 C94 132 98 124 95 116Z', '#a34a3b')
      + shape('M62 116 C58 104 44 102 36 110 C27 112 18 119 17 126 C19 133 32 134 44 133 C57 133 65 127 62 116Z', '#c0634c')
      + shape('M50 107 C54 98 62 93 70 93 C67 99 63 106 58 112Z M42 106 C44 98 50 93 56 92 C54 98 51 104 48 108Z', '#e2cfa0')
      + line('M38 119 C41 122 45 122 48 119', '#53231f', 1.8) + dot(22, 124, 1.2, '#53231f')
      + dot(17, 112, 3, '#cfd8d2', 0.28) + dot(21, 104, 4, '#cfd8d2', 0.2) + dot(17, 94, 5, '#cfd8d2', 0.12) + '</g>',
  },
  sunrise: {
    ground: ['#d79a6a', '#4c3c56'],
    line: '#f0cf9a',
    shades: { sky: ['#5a5680', '#b57f7c', '#eeb878', '#f3cd8c'] },
    picture: `<rect x="5" y="5" width="116" height="166" fill="${shade('sky')}"/>` + dot(63, 104, 52, '#ffe6b0', 0.14) + dot(63, 104, 38, '#ffe6b0', 0.2) + dot(63, 104, 24, '#ffebbd')
      + shape('M14 62 C18 56 26 56 29 60 C33 54 44 56 45 63 C50 63 51 68 46 68 H16 C10 68 10 63 14 62Z', '#f1cdb0', 'opacity="0.45"')
      + shape('M80 44 C83 39 90 39 92 43 C96 38 105 40 106 46 C111 46 112 51 107 51 H81 C76 51 76 45 80 44Z', '#f1cdb0', 'opacity="0.35"')
      + line('M50 78 q4 -4 7 0 q3 -4 7 0', '#5a4458', 1.5) + line('M70 70 q3 -3 5 0 q2 -3 5 0', '#5a4458', 1.3)
      + shape('M5 110 C24 96 44 104 63 110 C86 117 102 98 121 103 V171 H5Z', '#a97468') + shape('M5 124 C30 116 48 130 70 126 C92 122 106 114 121 122 V171 H5Z', '#7b5560') + shape('M5 146 C26 134 52 140 74 146 C96 151 110 142 121 140 V171 H5Z', '#513e50'),
  },
  tide: {
    ground: ['#3f86a0', '#12344e'],
    line: '#9fcfd6',
    shades: { air: ['#1d3f60', '#4a8ba2', '#86b9bb'], wave: ['#5ba6b8', '#2f7594', '#1b4d6c'] },
    picture: `<rect x="5" y="5" width="116" height="166" fill="${shade('air')}"/>` + dot(92, 40, 20, '#f2ecd2', 0.12) + dot(92, 40, 13, '#efe9d0', 0.9)
      + shape('M5 126 C22 122 30 104 40 86 C52 62 78 52 98 66 C112 77 109 94 96 97 C100 87 93 79 83 81 C70 84 66 100 71 113 C78 128 100 130 121 122 V171 H5Z', shade('wave'))
      + shape('M40 86 C52 62 78 52 98 66 C112 77 109 94 96 97 C102 84 94 72 80 72 C64 72 50 82 40 86Z', '#d5ebe6')
      + dot(96, 99, 3.6, '#d5ebe6') + dot(103, 97, 2.6, '#d5ebe6') + dot(90, 104, 2.4, '#d5ebe6', 0.8) + dot(98, 107, 1.8, '#d5ebe6', 0.7) + dot(108, 104, 1.6, '#d5ebe6', 0.7)
      + shape('M5 140 C24 131 42 145 63 140 C86 134 102 146 121 138 V171 H5Z', '#1a4a68') + shape('M5 155 C30 148 48 159 72 155 C92 152 108 158 121 153 V171 H5Z', '#143a55'),
  },
  night: {
    ground: ['#4a4470', '#171634'],
    line: '#9a93bd',
    shades: { dusk: ['#1b1b3d', '#37345f', '#6a5a86'] },
    picture: `<rect x="5" y="5" width="116" height="166" fill="${shade('dusk')}"/>` + dot(74, 58, 30, '#e8e0c0', 0.08)
      + shape('M80 36 C62 38 54 54 60 68 C66 81 82 84 92 75 C78 76 68 67 69 54 C70 46 74 40 80 36Z', '#e9e1c2')
      + [[26, 30, 1.3], [44, 22, 1], [104, 28, 1.2], [110, 58, 1], [22, 62, 1], [40, 48, 1.3], [98, 94, 1.1], [54, 96, 0.9]].map(([x, y, r]) => dot(x, y, r, '#e9e1c2', 0.75)).join('')
      + shape('M5 138 C26 126 50 132 70 134 C92 136 108 126 121 130 V171 H5Z', '#29264a')
      + line('M34 144 C36 122 32 108 26 94 M33 118 C40 108 46 104 54 102 M30 106 C24 102 20 98 14 98 M44 107 C46 102 46 98 46 93', '#17152f', 4) + line('M26 94 C24 88 20 84 17 82 M27 96 C30 90 31 86 31 80', '#17152f', 2.4)
      + shape('M47 100 C43 92 45 84 48 82 L51 84.5 L55 84.5 L58 82 C61 84 62 92 58 100Z', '#17152f') + dot(50.4, 88.4, 1.7, '#e6c878') + dot(55.4, 88.4, 1.7, '#e6c878')
      + shape('M5 152 C30 142 60 148 84 151 C102 153 112 147 121 146 V171 H5Z', '#1a1836'),
  },
  ember: {
    ground: ['#84402a', '#26141a'],
    line: '#cf8a54',
    picture: dot(63, 100, 48, '#d98046', 0.14) + dot(63, 104, 34, '#eaa05a', 0.16)
      + shape('M63 44 C70 64 94 76 90 106 C88 124 76 133 63 133 C49 133 36 123 36 105 C36 91 45 84 47 70 C54 77 57 84 57 91 C63 80 65 62 63 44Z', '#b4492f')
      + shape('M64 72 C70 86 82 93 80 110 C79 122 71 130 63 130 C53 130 46 121 47 109 C48 100 53 97 55 91 C60 96 61 99 61 103 C65 95 67 84 64 72Z', '#db8242')
      + shape('M64 97 C68 105 73 109 72 117 C71 125 67 128 63 128 C58 128 53 123 54 116 C55 110 62 107 64 97Z', '#f2cd84')
      + turned('<rect x="35" y="131" width="56" height="8" rx="4" fill="#6a4532"/>', 9, 63, 135) + turned('<rect x="35" y="131" width="56" height="8" rx="4" fill="#553627"/>', -9, 63, 135)
      + [[40, 58, 1.8], [86, 60, 1.5], [52, 40, 1.3], [78, 36, 1.7], [96, 82, 1.4], [30, 84, 1.4], [64, 28, 1.2], [34, 36, 1.1], [94, 42, 1.1]].map(([x, y, r]) => dot(x, y, r, '#efae66', 0.75)).join(''),
  },
  grove: {
    ground: ['#7f9f66', '#1c3426'],
    line: '#a9c08a',
    picture: dot(63, 74, 50, '#c5d79a', 0.16)
      + shape('M14 146 C30 138 96 138 112 146 C104 156 22 156 14 146Z', '#2c4a34')
      + shape('M54 140 C57 122 56 108 45 94 L51 90 C56 97 60 100 61 103 C62 96 61 88 59 78 L67 78 C66 90 66 98 67 102 C71 99 75 95 78 88 L84 92 C74 104 70 118 72 140 C76 145 84 148 92 149 H34 C44 148 51 145 54 140Z', '#553d2b')
      + dot(38, 82, 17, '#456f42') + dot(88, 80, 18, '#456f42') + dot(63, 86, 14, '#3d643c') + dot(46, 62, 19, '#55834c') + dot(80, 60, 20, '#55834c') + dot(63, 50, 19, '#659558') + dot(58, 68, 13, '#5f8f54')
      + dot(41, 56, 8, '#76a666', 0.7) + dot(76, 52, 9, '#76a666', 0.7) + dot(59, 43, 8, '#84b372', 0.7)
      + [[26, 112, 1.6], [98, 110, 1.4], [40, 126, 1.2], [88, 128, 1.5], [104, 128, 1.1], [22, 132, 1.1]].map(([x, y, r]) => dot(x, y, r, '#eadf9a', 0.85)).join(''),
  },
  book: {
    ground: ['#5c4a68', '#211a2c'],
    line: '#a08cae',
    picture: dot(63, 82, 44, '#e9d6a8', 0.09) + dot(63, 86, 30, '#e9d6a8', 0.1)
      + mirrored(shape('M63 124 C50 115 32 114 15 119 V78 C32 73 50 75 63 85Z', '#7c4c3a') + shape('M63 119 C51 110 34 109 19 113 V74 C34 70 51 72 63 81Z', '#e9dcbc') + shape('M63 119 C57 114 53 112 49 111 C54 100 56 88 53 75 C57 76 60 78 63 81Z', '#d3c3a0', 'opacity="0.7"'))
      + shape('M26 102 L34 88 L39 95 L43 90 L49 104 C41 101 33 101 26 102Z', '#a79a86') + dot(43, 82, 2.6, '#c79a5a')
      + shape('M83 84 C87 80 94 81 95 87 C100 88 100 95 94 95 C92 99 86 99 85 95 C79 95 78 88 83 84Z', '#8f9f78') + line('M89.5 96 C89 99 89 101 88 103', '#8a745c', 2)
      + FIVE.map((fill, at) => dot([29, 44, 63, 82, 97][at], [58, 44, 36, 44, 58][at], 4.4, fill, 0.92)).join(''),
  },
  laurel: {
    ground: ['#446052', '#17261f'],
    line: '#93ad8c',
    picture: dot(63, 88, 46, '#1f352b', 0.5) + mirrored(branch) + line('M53 122 C58 124 60 127 62 131 M73 122 C68 124 66 127 64 131', '#8a6f48', 2.6)
      + around(5, () => shape('M63 88 L55.5 77.7 L63 65 L70.5 77.7Z', GOLD) + shape('M63 88 L63 65 L70.5 77.7Z', '#b98f4c')),
  },
  compass: {
    ground: ['#3c6570', '#132a34'],
    line: '#8fb0ac',
    picture: dot(63, 88, 43, '#1d3f4a', 0.6) + `<circle cx="63" cy="88" r="43" fill="none" stroke="${GOLD}" stroke-width="2.4" opacity="0.8"/><circle cx="63" cy="88" r="27" fill="none" stroke="${GOLD}" stroke-width="1.4" opacity="0.4"/>`
      + turned(around(4, () => shape('M63 88 L57 80 L63 62 L69 80Z', '#8c9f94') + shape('M63 88 L63 62 L69 80Z', '#768a82')), 45)
      + around(4, () => shape('M63 88 L55.5 80 L63 49 L70.5 80Z', '#d8b771') + shape('M63 88 L63 49 L70.5 80Z', '#b99355'))
      + dot(63, 88, 4.6, '#efdcae') + dot(63, 45, 5, '#1d3f4a') + dot(63, 45, 3.6, '#c4604a'),
  },
  wings: {
    ground: ['#7584a6', '#262e48'],
    line: '#bcc4dc',
    picture: dot(63, 86, 48, '#dfe4f2', 0.1)
      + mirrored(feathers(7, -112, -22, 47, '#c3c6d3') + feathers(6, -104, -24, 35, '#d6d7de') + feathers(5, -96, -28, 23, '#e9e6e2'))
      + `<ellipse cx="63" cy="48" rx="13" ry="4.6" fill="none" stroke="#e6c880" stroke-width="2.6"/>`
      + dot(63, 98, 9, '#e6c880') + dot(63, 98, 6.4, '#7488b4') + dot(61, 95.8, 2, '#c9d4ec'),
  },
};

/** The back of someone who has not chosen one, and of anything this window does not know. */
export const FIRST_BACK = 'gems';

function draw({ ground, line: frame, shades = {}, picture }: Back): string {
  const stops = (colors: string[]) => colors.map((color, at) => `<stop offset="${at / (colors.length - 1)}" stop-color="${color}"/>`).join('');
  const down = Object.entries(shades).map(([name, colors]) => `<linearGradient id="${name}" x1="0" y1="0" x2="0" y2="1">${stops(colors)}</linearGradient>`).join('');
  const corner = shape('M13 13 C20 13 24 16 25 21 C20 20 16 18 13 13Z M13 13 C13 20 16 24 21 25 C20 20 18 16 13 13Z', frame, 'opacity="0.75"');
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 126 176" preserveAspectRatio="none"><defs><radialGradient id="ground" cx="0.5" cy="0.5" r="0.72">${stops(ground)}</radialGradient>${down}<clipPath id="inside"><rect x="5" y="5" width="116" height="166" rx="5"/></clipPath></defs>`
    + `<rect width="126" height="176" rx="7" fill="#17120e"/><rect x="5" y="5" width="116" height="166" rx="5" fill="url(#ground)"/><g clip-path="url(#inside)">${picture}</g>`
    + `<rect x="9.5" y="9.5" width="107" height="157" rx="4" fill="none" stroke="${frame}" stroke-width="1.4" opacity="0.6"/>${mirrored(corner + `<g transform="matrix(1 0 0 -1 0 176)">${corner}</g>`)}</svg>`;
}

const drawn = new Map<string, string>();

/** The picture of a back, as CSS shows it. */
export function backImage(id?: string | null): string {
  const back = id && Object.hasOwn(BACKS, id) ? id : FIRST_BACK;
  if (!drawn.has(back)) drawn.set(back, `url("data:image/svg+xml,${encodeURIComponent(draw(BACKS[back]))}")`);
  return drawn.get(back)!;
}

export const BACK_IDS = Object.keys(BACKS);
