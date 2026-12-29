/**
 * Civ13 inside Discord: thin wrapper delegating the proxy and web client to
 * core/tools/discord_activity/server.mjs with Civ13 plugins (hotel/, planners.mjs).
 */
import { readFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import {
  DEFAULT_GAME_ID,
  DEFAULT_GAME_NAME,
  DEFAULT_TGUI_DIR,
  DEFAULT_TGUI_REGEX,
  DiscordOAuth,
  PROFILE_ORIGIN,
  SESSION_COOKIE,
  checkConfig as coreCheckConfig,
  cookieOf,
  createApp as coreCreateApp,
  deviceOf,
  pageForFrame,
  parseCliArgs,
  playRequest,
  publicKey,
  signedUser,
  spacing,
} from '../../core/tools/discord_activity/server.mjs';

import { Hotel } from './hotel.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.join(HERE, '..', '..');
const DISCORD_ID = /^[1-9]\d{16,19}$/;
const CIV13_DEFAULTS = {
  defaultGameId: 'civ13',
  defaultGameName: 'Civ13',
  defaultGameDescription: 'Persistent nations and towns where your characters live between visits.',
  defaultGameCategory: 'Persistent',
  hotelName: 'Hotel Delphine',
  hotelDescription: 'Walk around, chat, dance, and arrange rooms together.',
  hotelCategory: 'Social',
  defaultTguiDir: 'UI/tgui',
  defaultTguiRegex: '^(civ13-tgui(?:-bootstrap)?)(?:\\.[0-9a-f]{1,32})?\\.(js|css)$',
  profileOrigin: 'https://civ13.com',
  sessionCookie: 'civ13_session',
  stateCookie: 'civ13_oauth_state',
  deviceCookie: 'civ13_device',
  pluginDir: HERE,
  publicDirs: [path.join(HERE, 'public')],
  repoRoot: REPO_ROOT,
};

export {
  DEFAULT_GAME_ID,
  DEFAULT_GAME_NAME,
  DEFAULT_TGUI_DIR,
  DEFAULT_TGUI_REGEX,
  DiscordOAuth,
  PROFILE_ORIGIN,
  SESSION_COOKIE,
  cookieOf,
  deviceOf,
  pageForFrame,
  parseCliArgs,
  playRequest,
  publicKey,
  signedUser,
  spacing,
};

function checkHotelModerators(value) {
  if (value === undefined || value === null) return [];
  if (!Array.isArray(value) || !value.every(id => typeof id === 'string' && DISCORD_ID.test(id))) {
    throw new Error('hotel_moderators must be a list of Discord IDs');
  }
  return [...new Set(value)];
}

export function checkConfig(raw, defaults = {}) {
  if (raw && raw.public_url === '') throw new Error('public_url must be an http(s) address');
  const hotelModerators = checkHotelModerators(raw?.hotel_moderators ?? defaults.hotelModerators);
  const config = coreCheckConfig(raw, { ...CIV13_DEFAULTS, ...defaults });
  config.hotel_moderators = hotelModerators;
  return config;
}

export function createApp(raw, options = {}) {
  const hasExplicitMods = raw?.hotel_moderators !== undefined || options.hotelModerators !== undefined;
  const hotelModerators = hasExplicitMods ? checkHotelModerators(raw?.hotel_moderators ?? options.hotelModerators) : undefined;
  const useDefaultHotel = options.hotel === undefined && raw?.hotel && raw?.hotel_module === undefined && !process.env.DISCORD_ACTIVITY_HOTEL_MODULE;
  const hotelOption = useDefaultHotel
    ? {
        Hotel: class ConfiguredHotel extends Hotel {
          constructor(game, files, land, root) {
            super(game, files, land, root, hotelModerators !== undefined ? { moderators: hotelModerators } : {});
          }
        },
      }
    : options.hotel;
  return coreCreateApp(raw, { ...CIV13_DEFAULTS, ...options, ...(hotelOption !== undefined ? { hotel: hotelOption } : {}) });
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) {
  const { configPath, overrides } = parseCliArgs(process.argv.slice(2));
  if (!configPath) {
    console.error('Usage: node server.mjs --config <file> [--modes-file <file>] [--hotel <land id>] [--hotel-root <folder>]');
    process.exit(2);
  }
  const rawConfig = JSON.parse((await readFile(configPath, 'utf8')).replace(/^\ufeff/, ''));
  const { server, config } = await createApp({ ...rawConfig, ...overrides });
  const label = config.app_name ?? Object.values(config.games)[0]?.name ?? DEFAULT_GAME_NAME;
  server.listen(config.port, '127.0.0.1', () => console.log(`${label} in Discord: listening on 127.0.0.1:${server.address().port}`));
}
