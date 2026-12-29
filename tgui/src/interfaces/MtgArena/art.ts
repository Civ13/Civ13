import { useEffect, useLayoutEffect, useRef, useState } from 'react';

const SAFE_SCRYFALL_ID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
/** The picture host of the card database, which sorts its files by the first letters of their ids. */
const SCRYFALL_HOST = /^https:\/\/cards\.scryfall\.io$/;
/** The back of every Magic card, for whoever has not chosen another. */
export const CLASSIC_BACK = '0aeebaf5-8c7d-4636-9e82-8c27447861f7';
/** How long a picture stays after its card went out of sight, in milliseconds. */
export const ART_KEEP = 20_000;
/** Retry delays in milliseconds when a card image hits a transient load error. */
export const ART_RETRY_DELAYS = [1500, 4000] as const;
/** How far out of sight a card may be when its picture is fetched. */
const ART_AHEAD = '150px';

/** The whole card in two sizes, or only its painting. */
export type ArtSize = 'small' | 'normal' | 'art_crop';

/** The address of a card's picture, or null when there is none to show. */
export function cardImageUrl(assetBaseUrl: string | null | undefined, scryfallId: string | null | undefined, size: ArtSize = 'small', face: 'front' | 'back' = 'front'): string | null {
  if (!assetBaseUrl || !scryfallId || !SAFE_SCRYFALL_ID.test(scryfallId)) return null;
  const base = assetBaseUrl.replace(/\/+$/, '');
  const id = scryfallId.toLowerCase();
  return SCRYFALL_HOST.test(base) ? `${base}/${size}/${face}/${id[0]}/${id[1]}/${id}.jpg` : `${base}/${size}/${face}/${id}.webp`;
}

/** The back of a card as CSS shows it, or nothing when there is no picture to show: the card is plain then. */
export function backImage(assetBaseUrl: string | null | undefined, back?: string | null, size: 'small' | 'normal' = 'small'): string | undefined {
  if (!assetBaseUrl) return undefined;
  const base = assetBaseUrl.replace(/\/+$/, '');
  const id = (back && SAFE_SCRYFALL_ID.test(back) ? back : CLASSIC_BACK).toLowerCase();
  return SCRYFALL_HOST.test(base) ? `url("https://backs.scryfall.io/${size}/${id[0]}/${id[1]}/${id}.jpg")` : `url("${base}/${size}/cardback/${id}.webp")`;
}

/**
 * Streams the picture of one card: fetched when its element comes into sight,
 * retried briefly on transient errors, and let go of when that has been out of
 * sight, or the window hidden, for a while. The browser keeps the file, so it
 * comes back without a download.
 */
export function useCardArt<T extends Element>(url: string | null) {
  const ref = useRef<T>(null);
  const [wanted, setWanted] = useState(false);
  const [arrived, setArrived] = useState<string | null>(null);
  const [failed, setFailed] = useState<string | null>(null);
  const [attempt, setAttempt] = useState(0);

  const any = url !== null;

  // Another picture, such as a card's back, has still to arrive.
  useLayoutEffect(() => {
    setArrived(null);
    setFailed(null);
    setAttempt(0);
  }, [url]);
  useEffect(() => {
    const element = ref.current;
    if (!any || !element) return;
    let inSight = typeof IntersectionObserver === 'undefined';
    let release: ReturnType<typeof setTimeout> | undefined;
    const update = () => {
      clearTimeout(release);
      release = undefined;
      if (inSight && !document.hidden) setWanted(true);
      else release = setTimeout(() => {
        setWanted(false);
        setArrived(null);
        setFailed(null);
        setAttempt(0);
      }, ART_KEEP);
    };
    const observer = inSight ? null : new IntersectionObserver(entries => {
      inSight = entries[entries.length - 1].isIntersecting;
      update();
    }, { rootMargin: ART_AHEAD });
    observer?.observe(element);
    if (!observer) update();
    document.addEventListener('visibilitychange', update);
    return () => {
      clearTimeout(release);
      observer?.disconnect();
      document.removeEventListener('visibilitychange', update);
    };
  }, [any]);

  useEffect(() => {
    if (!wanted || !url || failed !== url || attempt >= ART_RETRY_DELAYS.length) return;
    const delay = ART_RETRY_DELAYS[attempt];
    const timer = setTimeout(() => {
      setFailed(null);
      setAttempt(prev => prev + 1);
    }, delay);
    return () => clearTimeout(timer);
  }, [wanted, url, failed, attempt]);

  const src = wanted && url !== failed ? url : null;
  return {
    ref,
    imgRef: (img: HTMLImageElement | null) => {
      if (img && url && img.complete && img.naturalWidth > 0) setArrived(url);
    },
    src,
    imgKey: src ? `${src}#${attempt}` : '',
    shown: src !== null && src === arrived,
    onLoad: () => setArrived(url),
    onError: () => setFailed(url),
  };
}
