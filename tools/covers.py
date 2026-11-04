#!/usr/bin/env python3
"""Find song covers for the browser, for a reviewer (person or small model) to verify.

Candidates, anime art first (so a song's anime is recognisable at a glance):
  1. editions of the song's releases marked as anime editions (アニメ盤 / 期間生産限定盤 jackets),
  2. the anime's poster from AniList, for the series named in the song's subtitle,
  3. the regular front covers of releases with the song (iTunes Japan, VocaDB, Deezer).
NAMCO Original songs (made for the game) instead get the Taiko no Tatsujin soundtrack the song
is on (earliest first, from covers/taiko_soundtracks.json): usually the only release they have.
Nothing is saved as a cover until a reviewer accepts it.

  covers.py search [--cat Anime] [--song DIR] [--limit N] [--jobs J] [--redo]
      look up candidates for songs not yet searched (fast parallel search)
  covers.py next [--thumbs]     print the next song waiting for review (exit 1 when none)
  covers.py show DIR [--thumbs] print one song's review task
  covers.py accept DIR N [--note TEXT]   save candidate N's cover as covers/DIR/cover.jpg
  covers.py reject DIR --reason TEXT     no cover for this song
  covers.py undo DIR            back to "waiting for review" (removes an accepted cover)
  covers.py status              counts per state

Each song has its own folder, covers/<song folder>/: cover.jpg (what the browser shows),
source.md (where it came from) and, while it waits for review with --thumbs, candidates/N.jpg
(small previews for a reviewer that can look at images; removed once decided). Review state:
covers/review.json. Rules for the reviewer: covers/VERIFY.md.
"""
import argparse, concurrent.futures, http.client, json, os, re, shutil, sys, threading, time, unicodedata, urllib.parse, urllib.request, urllib.error

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROOT = os.path.dirname(GAME)
LIBRARY = os.path.join(ROOT, 'taiko_library')
CATALOG = os.path.join(ROOT, 'taiko_sim', 'catalog.json')
COVERS = os.path.join(GAME, 'covers')
STATE = os.path.join(COVERS, 'review.json')
ARTISTS = os.path.join(COVERS, 'artist_names.json')  # cache: artist id -> [ja/en names]
TAIKO_OST = os.path.join(COVERS, 'taiko_soundtracks.json')  # pre-indexed Taiko soundtracks
UA = 'Mozilla/5.0 (compatible; taiko-practice-covers/0.2)'
MAX_CANDIDATES = 6
ANIME_WORDS = ('アニメ盤', '期間生産限定', '期間限定', 'limited anime', 'anime edition', 'tvアニメ盤')
VOCALOID_WORDS = ('vocaloid', 'miku', 'rin', 'len', 'luka', 'gumi', 'ia', 'flower', 'kaito', 'meiko', 'teto', '初音ミク', '鏡音', '巡音', '重音テト', '可不', 'kafu', 'ずんだもん')
IMAGE_EXTS = ('.jpg', '.jpeg', '.png', '.webp')


# ---------- fast keep-alive web client ----------

_tls = threading.local()


def _conn(host):
    conns = getattr(_tls, 'conns', None)
    if conns is None:
        conns = _tls.conns = {}
    c = conns.get(host)
    if c is None:
        c = conns[host] = http.client.HTTPSConnection(host, timeout=15)
    return c


def _drop_conn(host):
    conns = getattr(_tls, 'conns', None)
    if conns and host in conns:
        try:
            conns.pop(host).close()
        except Exception:
            pass


def get(url, raw=False, tries=3):
    """Fast GET with persistent HTTPS keep-alive per thread and automatic redirect handling."""
    for attempt in range(tries):
        u = urllib.parse.urlsplit(url)
        host = u.netloc
        path = (u.path or '/') + ('?' + u.query if u.query else '')
        try:
            conn = _conn(host)
            conn.request('GET', path, headers={
                'User-Agent': UA,
                'Accept': '*/*' if raw else 'application/json',
                'Connection': 'keep-alive',
            })
            resp = conn.getresponse()
            data = resp.read()
            if resp.status in (301, 302, 303, 307, 308):
                loc = resp.getheader('Location')
                if loc:
                    url = urllib.parse.urljoin(url, loc)
                    continue
                return None
            if resp.status == 404:
                return None
            if resp.status == 200:
                return data if raw else json.loads(data)
            _drop_conn(host)
            if resp.status in (403, 429, 500, 502, 503) and attempt < tries - 1:
                time.sleep(0.5 * (2 ** attempt))
                continue
        except Exception:
            _drop_conn(host)
            if attempt < tries - 1:
                time.sleep(0.4 * (attempt + 1))
                continue
    # Fallback to urllib if keep-alive failed
    try:
        req = urllib.request.Request(url, headers={'User-Agent': UA})
        with urllib.request.urlopen(req, timeout=20) as r:
            data = r.read()
            return data if raw else json.loads(data)
    except Exception:
        return None


def post_json(url, body, tries=3):
    u = urllib.parse.urlsplit(url)
    host = u.netloc
    path = u.path or '/'
    payload = json.dumps(body).encode('utf-8')
    for attempt in range(tries):
        try:
            conn = _conn(host)
            conn.request('POST', path, body=payload, headers={
                'User-Agent': UA,
                'Content-Type': 'application/json',
                'Accept': 'application/json',
                'Connection': 'keep-alive',
            })
            resp = conn.getresponse()
            data = resp.read()
            if resp.status == 200:
                return json.loads(data)
            _drop_conn(host)
            if resp.status in (429, 500, 502, 503) and attempt < tries - 1:
                time.sleep(0.5 * (2 ** attempt))
                continue
        except Exception:
            _drop_conn(host)
            if attempt < tries - 1:
                time.sleep(0.4 * (attempt + 1))
                continue
    return None


# ---------- songs & text normalization ----------

_DIGRAPHS = {
    'きゃ':'kya','きゅ':'kyu','きょ':'kyo','しゃ':'sha','しゅ':'shu','しょ':'sho',
    'ちゃ':'cha','ちゅ':'chu','ちょ':'cho','にゃ':'nya','にゅ':'nyu','にょ':'nyo',
    'ひゃ':'hya','ひゅ':'hyu','ひょ':'hyo','みゃ':'mya','みゅ':'myu','みょ':'myo',
    'りゃ':'rya','りゅ':'ryu','りょ':'ryo','ぎゃ':'gya','ぎゅ':'gyu','ぎょ':'gyo',
    'じゃ':'ja','じゅ':'ju','じょ':'jo','びゃ':'bya','びゅ':'byu','びょ':'byo',
    'ぴゃ':'pya','ぴゅ':'pyu','ぴょ':'pyo','ふぁ':'fa','ふぃ':'fi','ふぇ':'fe','ふぉ':'fo',
    'てぃ':'ti','でぃ':'di','とぅ':'tu','どぅ':'du','うぃ':'wi','うぇ':'we','うぉ':'wo',
    'ゔぁ':'va','ゔぃ':'vi','ゔ':'vu','ゔぇ':'ve','ゔぉ':'vo','しぇ':'she','ちぇ':'che','じぇ':'je',
}
_MONO = {
    'あ':'a','い':'i','う':'u','え':'e','お':'o','か':'ka','き':'き'[0].replace('き','ki'),'く':'ku','け':'ke','こ':'ko',
    'さ':'sa','し':'shi','す':'su','せ':'se','そ':'so','た':'ta','ち':'chi','つ':'tsu','て':'te','と':'to',
    'な':'na','に':'ni','ぬ':'nu','ね':'ne','の':'no','は':'ha','ひ':'hi','ふ':'fu','へ':'he','ほ':'ho',
    'ま':'ma','み':'mi','む':'mu','め':'me','も':'mo','や':'ya','ゆ':'yu','よ':'yo',
    'ら':'ra','り':'ri','る':'ru','れ':'re','ろ':'ro','わ':'wa','ゐ':'i','ゑ':'e','を':'o','ん':'n',
    'が':'ga','ぎ':'gi','ぐ':'gu','げ':'ge','ご':'ご'[0].replace('ご','go'),'ざ':'za','じ':'ji','ず':'zu','ぜ':'ぜ'[0].replace('ぜ','ze'),'ぞ':'zo',
    'だ':'da','ぢ':'ji','づ':'zu','で':'de','ど':'do','ば':'ba','び':'bi','ぶ':'bu','べ':'be','ぼ':'bo',
    'ぱ':'pa','ぴ':'pi','ぷ':'pu','ぺ':'pe','ぽ':'po','ぁ':'a','ぃ':'i','ぅ':'u','ぇ':'e','ぉ':'o',
    'ゃ':'ya','ゅ':'yu','ょ':'yo','ゎ':'wa',
}


def kana_to_romaji(text):
    text = unicodedata.normalize('NFKC', text or '')
    hira = ''.join(chr(ord(c) - 0x60) if 0x30A1 <= ord(c) <= 0x30F4 else c for c in text)
    out, i = [], 0
    while i < len(hira):
        if hira[i] in ('っ', 'ッ') and i + 1 < len(hira):
            nxt = _DIGRAPHS.get(hira[i+1:i+3]) or _MONO.get(hira[i+1], '')
            if nxt:
                out.append(nxt[0])
            i += 1
            continue
        if hira[i] == 'ー':
            i += 1
            continue
        if i + 1 < len(hira) and hira[i:i+2] in _DIGRAPHS:
            out.append(_DIGRAPHS[hira[i:i+2]])
            i += 2
            continue
        out.append(_MONO.get(hira[i], hira[i]))
        i += 1
    return ''.join(out)


def has_cjk(s):
    return any(0x4E00 <= ord(c) <= 0x9FFF for c in (s or ''))


def bare(title):
    """A title without the game's version tags or trailing reading hints."""
    if not title:
        return ''
    t = re.sub(r'\s*[-－~～]\s*[^-－~～]{1,24}\s*[-－~～]\s*$', '', title)
    t = re.sub(r'\s*[(（][^()（）]*(ver\.?|version|edit|size|cut|mix|新曲|旧曲|裏)[^()（）]*[)）]\s*$', '', t, flags=re.I)
    return t.strip() or title


def strip_parens(title):
    """Strip trailing parenthetical reading hint: '＋♂(プラス男子)' -> '＋♂'."""
    if not title:
        return ''
    t = re.sub(r'\s*[(（][^()（）]{1,25}[)）]\s*$', '', bare(title)).strip()
    return t or bare(title)


def same_title(a, b):
    """Titles equal up to punctuation, width and case (～ = 〜, Ⅱ = II, ！ = !)."""
    k = lambda x: re.sub(r'[\W_]+', '', unicodedata.normalize('NFKC', x or '').casefold())
    return bool(k(a)) and k(a) == k(b)


def same_name(a, b):
    """Artist names equal up to accents, case, punctuation, word order, Kana/Romaji and long vowels."""
    def keys(n):
        s = kana_to_romaji(n or '')
        s = unicodedata.normalize('NFKD', s)
        s = ''.join(ch for ch in s if not unicodedata.combining(ch)).casefold()
        words = re.findall(r'\w+', s)
        words = [re.sub(r'ou|oo', 'o', re.sub(r'uu', 'u', w.replace('y', 'i'))) for w in words]
        return ''.join(words), ''.join(sorted(words))
    ka1, ka2 = keys(a)
    kb1, kb2 = keys(b)
    if not ka1 or not kb1:
        return False
    if ka1 == kb1 or ka2 == kb2:
        return True
    return len(ka1) >= 4 and len(kb1) >= 4 and (ka1 in kb1 or kb1 in ka1)


def tja_header(path):
    raw = open(path, 'rb').read()
    for enc in ('utf-8-sig', 'cp932', 'latin-1'):
        try:
            text = raw.decode(enc)
            break
        except UnicodeDecodeError:
            continue
    head = {}
    for line in text.splitlines():
        if line.startswith('#START'):
            break
        m = re.match(r'^([A-Z]+):(.*)$', line.strip())
        if m and m.group(1) not in head:
            head[m.group(1)] = m.group(2).strip()
    return head


def song_info(entry):
    """What we know to search with and to show the reviewer."""
    head = tja_header(os.path.join(LIBRARY, entry['tja']))
    sub = entry.get('sub', '') or head.get('SUBTITLE', '').lstrip('-')
    artist = re.split(r'\s+feat\.?\s+|\s*/\s*', sub)[0].strip() if sub else ''
    return {
        'dir': entry['dir'], 'title': entry['title'], 'title_ja': head.get('TITLEJA', ''),
        'subtitle': sub, 'subtitle_ja': head.get('SUBTITLEJA', '').lstrip('-'),
        'artist_guess': artist, 'category': entry.get('cat', ''),
    }


def series_names(info):
    """The anime/game the song is from, as named in the subtitles."""
    raw = []
    if '/' in info['subtitle']:
        raw.append(info['subtitle'].split('/', 1)[1].strip())
    m = re.search(r'「(.+?)」', info.get('subtitle_ja') or '')
    if m:
        raw.append(m.group(1).strip())

    out = []
    for name in raw:
        norm = unicodedata.normalize('NFKC', name).replace('’', "'").replace('”', '"').replace('“', '"')
        for cand in [
            name,
            norm,
            re.sub(r'([a-z])([A-Z])', r'\1 \2', norm),
            re.sub(r'\bOO\b', '00', norm),
            re.sub(r'Pok[eé]mon\s+(the\s+Series[：:]?\s*)+', 'Pokemon ', norm, flags=re.I),
            re.sub(r'Pok[eé]mon\s*', 'Pokemon ', norm, flags=re.I),
            re.sub(r'\s*[-－~～]\s*[^-－~～]{1,24}\s*[-－~～]?\s*$', '', norm),
            re.sub(r'(より|主題歌|エンディング|オープニング)$', '', norm).strip(),
            re.sub(r'\s*[:：].*$', '', norm).strip(),
        ]:
            cand = cand.strip()
            if cand and cand not in out:
                out.append(cand)
    return out


# ---------- artist name cache (iTunes en_us + MusicBrainz aliases) ----------

_names_lock = threading.Lock()
_names = None


def _load_names():
    global _names
    with _names_lock:
        if _names is None:
            _names = json.load(open(ARTISTS, encoding='utf-8')) if os.path.exists(ARTISTS) else {}
        return _names


def resolve_itunes_artists(artist_ids):
    """Batch-lookup English/Romaji names for iTunes artistIds in a single HTTP request."""
    names = _load_names()
    missing = [str(aid) for aid in set(artist_ids) if aid and ('itunes:' + str(aid)) not in names]
    if missing:
        batch = ','.join(missing[:40])
        res = get('https://itunes.apple.com/lookup?id=%s&country=JP&lang=en_us' % batch) or {}
        found = {}
        for r in res.get('results', []):
            aid = str(r.get('artistId', ''))
            if aid and r.get('artistName'):
                found[aid] = [r['artistName']]
        with _names_lock:
            for aid in missing[:40]:
                names['itunes:' + aid] = found.get(aid, [])
            try:
                tmp = ARTISTS + '.tmp'
                json.dump(names, open(tmp, 'w', encoding='utf-8'), ensure_ascii=False)
                os.replace(tmp, ARTISTS)
            except Exception:
                pass
    return {aid: names.get('itunes:' + str(aid), []) for aid in artist_ids if aid}


def check_artist_match(artist_guess, cand_artist, extra_names=()):
    """Return True ('yes'), False ('NO'), or None ('unknown' when scripts differ with Kanji)."""
    if not artist_guess or not cand_artist:
        return None
    all_cand_names = [cand_artist] + list(extra_names or [])
    # Split multi-artist credits like "After the Rain (そらる×まふまふ)" or "A, B & C"
    parts = [cand_artist]
    for n in list(all_cand_names):
        parts.extend(re.split(r'\s*[,&×/／()（）]\s*|\s+feat\.?\s+|\s+with\s+', n))
    all_cand_names.extend(p.strip() for p in parts if p.strip())
    # Also check cached aliases if any known name is in artist_names.json
    names_cache = _load_names()
    for vals in names_cache.values():
        if any(c in vals for c in all_cand_names):
            all_cand_names.extend(vals)
            break
    for n in all_cand_names:
        if same_name(artist_guess, n):
            return True
    # If one has Kanji and the other doesn't, script difference prevents phonetic comparison -> unknown
    if has_cjk(artist_guess) != any(has_cjk(n) for n in all_cand_names):
        return None
    return False


# ---------- candidate sources ----------

_ost_cache = None
_ost_lock = threading.Lock()


def taiko_soundtracks(info):
    """Instant lookup in pre-indexed Taiko no Tatsujin soundtracks (covers/taiko_soundtracks.json)."""
    global _ost_cache
    with _ost_lock:
        if _ost_cache is None:
            _ost_cache = json.load(open(TAIKO_OST, encoding='utf-8')) if os.path.exists(TAIKO_OST) else []
    titles = list(dict.fromkeys(t for t in (
        info['title_ja'], bare(info['title_ja']), strip_parens(info['title_ja']),
        info['title'], bare(info['title']), strip_parens(info['title'])
    ) if t))
    out = []
    seen = set()
    for g in _ost_cache:
        rgid = g.get('release_group') or g.get('title')
        if rgid in seen:
            continue
        matched_tr = next((tr for tr in g.get('tracks', []) if any(same_title(tr, t) for t in titles)), None)
        if matched_tr:
            seen.add(rgid)
            c = dict(g)
            c.pop('tracks', None)
            c['artist_match'] = None
            c['score'] = 100
            c['found_by'] = ['song "%s" on this soundtrack' % matched_tr]
            out.append(c)
            if len(out) >= 4:
                break
    return out


def anime_posters(info):
    """AniList posters for the anime series named in the subtitle (at most 3)."""
    if info['category'] != 'Anime' and 'アニメ' not in (info.get('subtitle_ja') or ''):
        return []
    found = {}
    for name in series_names(info):
        q = 'query($s:String){Page(perPage:3){media(search:$s,type:ANIME){id siteUrl format seasonYear title{romaji english native} coverImage{extraLarge large}}}}'
        res = post_json('https://graphql.anilist.co', {'query': q, 'variables': {'s': name}}) or {}
        for m in ((res.get('data') or {}).get('Page') or {}).get('media') or []:
            if m['id'] in found or not (m.get('coverImage') or {}).get('extraLarge'):
                continue
            t = m['title']
            found[m['id']] = {
                'source': 'anilist', 'anime_art': True, 'anilist': m['siteUrl'],
                'title': t.get('english') or t.get('romaji') or t.get('native') or '?',
                'title_other': ' / '.join(x for x in (t.get('romaji'), t.get('native')) if x and x != t.get('english')),
                'type': 'Anime poster', 'format': m.get('format') or '?', 'year': m.get('seasonYear'),
                'searched_as': name, 'artist': '', 'artist_match': None, 'secondary': [], 'score': 0,
                'found_by': ['anime matching the subtitle\'s series "%s"' % name],
                'cover_500': m['coverImage']['extraLarge'], 'cover_250': m['coverImage'].get('large') or m['coverImage']['extraLarge'],
            }
        if found:
            break
    return list(found.values())[:3]


def itunes_releases(info, titles):
    """Search iTunes Japan for singles/albums containing the song (returns front covers directly)."""
    groups = {}
    queries = []
    primary_t = titles[0] if titles else info['title']
    if info['artist_guess']:
        queries.append('%s %s' % (primary_t, info['artist_guess']))
    for t in titles[:3]:
        if t not in queries:
            queries.append(t)

    for q in queries[:2]:
        path = '/search?' + urllib.parse.urlencode({
            'term': q, 'country': 'JP', 'lang': 'ja_jp', 'media': 'music', 'entity': 'song', 'limit': 12
        })
        res = get('https://itunes.apple.com' + path) or {}
        for r in res.get('results', []):
            cid = str(r.get('collectionId') or r.get('trackId') or '')
            art100 = r.get('artworkUrl100') or ''
            if not cid or not art100:
                continue
            tr_name = r.get('trackName') or ''
            col_name = r.get('collectionName') or tr_name
            artist = r.get('artistName') or ''
            # Check if track title or collection title reasonably matches one of our titles
            title_ok = any(
                same_title(tr_name, t) or same_title(bare(tr_name), t) or same_title(strip_parens(tr_name), t)
                or same_title(col_name, t)
                or (len(t) >= 2 and (t.casefold() in tr_name.casefold() or t.casefold() in col_name.casefold()))
                for t in titles
            )
            if not title_ok:
                continue
            # Clean iTunes "- Single" / "- EP" suffix into primary type
            ctype = 'Album'
            clean_col = col_name
            if re.search(r'\s+-\s*Single\s*$', col_name, flags=re.I):
                ctype = 'Single'
                clean_col = re.sub(r'\s+-\s*Single\s*$', '', col_name, flags=re.I).strip()
            elif re.search(r'\s+-\s*EP\s*$', col_name, flags=re.I):
                ctype = 'EP'
                clean_col = re.sub(r'\s+-\s*EP\s*$', '', col_name, flags=re.I).strip()

            secondary = []
            low_both = (col_name + ' ' + tr_name).casefold()
            if any(w in low_both for w in ('best', 'ベスト', 'collection', 'コレクション', 'compilation', 'コンピレーション', 'オムニバス')) or 'various' in artist.casefold():
                secondary.append('Compilation')
            if any(w in low_both for w in ('live', 'ライブ', 'concert')):
                secondary.append('Live')
            if any(w in low_both for w in ('remix', 'リミックス')):
                secondary.append('Remix')
            if any(w in low_both for w in ('karaoke', 'カラオケ', 'instrumental', 'オルゴール', 'music box', 'piano')):
                secondary.append('Karaoke')

            is_anime_ed = any(w in low_both for w in ANIME_WORDS)
            edition = 'アニメ盤 / 期間生産限定盤' if is_anime_ed else ''

            g = groups.setdefault(cid, {
                'source': 'itunes', 'anime_art': is_anime_ed,
                'release_group': 'itunes-' + cid, 'cover_release': cid,
                'url': r.get('collectionViewUrl') or r.get('trackViewUrl') or '',
                'title': clean_col, 'type': ctype, 'secondary': secondary,
                'artist': artist, 'artist_id': r.get('artistId'),
                'edition': edition, 'found_by': [],
                'score': 100 if any(same_title(tr_name, t) for t in titles) else 85,
                'cover_500': re.sub(r'\d+x\d+bb', '600x600bb', art100),
                'cover_250': re.sub(r'\d+x\d+bb', '300x300bb', art100),
            })
            via = 'song "%s" on this release' % tr_name
            if via not in g['found_by']:
                g['found_by'].append(via)
            if any(same_title(clean_col, t) for t in titles) and 'release titled like the song' not in g['found_by']:
                g['found_by'].insert(0, 'release titled like the song')
        if len(groups) >= 4:
            break

    # Batch-resolve English artist names on iTunes for accurate artist_match
    aids = [g['artist_id'] for g in groups.values() if g.get('artist_id')]
    en_map = resolve_itunes_artists(aids) if (aids and info['artist_guess']) else {}
    for g in groups.values():
        aid = g.get('artist_id')
        en_names = en_map.get(aid, [])
        if en_names and en_names[0] != g['artist'] and not is_ascii_name(g['artist']):
            g['artist_en'] = en_names[0]
        g['artist_match'] = check_artist_match(info['artist_guess'], g['artist'], en_names)
        if g['artist_match'] is False:
            g['anime_art'] = False
            g['edition'] = ''
    return list(groups.values())


def is_ascii_name(s):
    return all(ord(c) < 0x0250 for c in (s or ''))


def vocadb_releases(info, titles):
    """Search VocaDB for Vocaloid songs and their original album/single covers."""
    sub_low = (info['subtitle'] + ' ' + info['subtitle_ja']).casefold()
    if info['category'] != 'VOCALOID™ Music' and not any(w in sub_low for w in VOCALOID_WORDS):
        return []
    out = {}
    for t in titles[:2]:
        path = '/api/songs?' + urllib.parse.urlencode({
            'query': t, 'fields': 'Albums,MainPicture', 'maxResults': 5, 'sort': 'RatingScore', 'nameMatchMode': 'Auto'
        })
        res = get('https://vocadb.net' + path) or {}
        for item in res.get('items', []):
            sname = item.get('name') or ''
            if not any(same_title(sname, x) or x.casefold() in sname.casefold() for x in titles):
                continue
            artist_str = item.get('artistString') or ''
            am = check_artist_match(info['artist_guess'], artist_str)
            for alb in (item.get('albums') or [])[:4]:
                aid = str(alb.get('id') or '')
                aname = alb.get('name') or ''
                disc_type = alb.get('discType') or 'Album'
                if not aid or aid in out:
                    continue
                secondary = ['Compilation'] if ('various' in artist_str.casefold() or 'exit tunes' in aname.casefold()) else []
                cover_url = 'https://vocadb.net/Album/CoverPicture/%s' % aid
                out[aid] = {
                    'source': 'vocadb', 'anime_art': False,
                    'release_group': 'vocadb-' + aid, 'cover_release': aid,
                    'url': 'https://vocadb.net/Al/%s' % aid,
                    'title': aname, 'type': 'Single' if disc_type == 'Single' else 'Album',
                    'secondary': secondary, 'artist': artist_str,
                    'artist_match': am, 'score': 95,
                    'found_by': ['song "%s" on this VocaDB release' % sname],
                    'cover_500': cover_url, 'cover_250': cover_url,
                }
        if out:
            break
    return list(out.values())[:4]


def deezer_releases(info, titles):
    """Fast fallback search via Deezer API when iTunes/VocaDB found few candidates."""
    out = {}
    primary_t = titles[0] if titles else info['title']
    q = ('%s %s' % (primary_t, info['artist_guess'])).strip()
    for query in ([q, primary_t] if info['artist_guess'] else [primary_t]):
        path = '/search?' + urllib.parse.urlencode({'q': query, 'limit': 8})
        res = get('https://api.deezer.com' + path) or {}
        for r in res.get('data', []):
            alb = r.get('album') or {}
            aid = str(alb.get('id') or '')
            c500 = alb.get('cover_big') or alb.get('cover_xl') or ''
            c250 = alb.get('cover_medium') or c500
            if not aid or not c500 or aid in out:
                continue
            tr_name = r.get('title') or ''
            col_name = alb.get('title') or tr_name
            artist = (r.get('artist') or {}).get('name') or ''
            if not any(same_title(tr_name, t) or t.casefold() in tr_name.casefold() or t.casefold() in col_name.casefold() for t in titles):
                continue
            am = check_artist_match(info['artist_guess'], artist)
            out[aid] = {
                'source': 'deezer', 'anime_art': False,
                'release_group': 'deezer-' + aid, 'cover_release': aid,
                'url': 'https://www.deezer.com/album/%s' % aid,
                'title': col_name, 'type': 'Single' if same_title(col_name, tr_name) else 'Album',
                'secondary': [], 'artist': artist,
                'artist_match': am, 'score': 90,
                'found_by': ['song "%s" on this release' % tr_name],
                'cover_500': c500, 'cover_250': c250,
            }
        if out:
            break
    return list(out.values())[:4]


def candidates_for(info):
    """Find candidate covers quickly: Taiko OSTs for NAMCO Originals, else anime editions,
    AniList posters, and iTunes JP / VocaDB / Deezer release covers."""
    titles = []
    for raw_t in (info['title_ja'], info['title']):
        for variant in (raw_t, bare(raw_t), strip_parens(raw_t)):
            if variant and variant not in titles:
                titles.append(variant)

    if info['category'] == 'NAMCO Original':
        soundtracks = taiko_soundtracks(info)
        # Only query iTunes for composer's own release if we have an artist guess and few OST hits
        own = []
        if info['artist_guess'] and len(soundtracks) < 2:
            own = [c for c in itunes_releases(info, titles) if c.get('artist_match') is True or '太鼓の達人' in c.get('artist', '')]
        return (soundtracks + own)[:MAX_CANDIDATES], []

    posters = anime_posters(info)
    releases = itunes_releases(info, titles)
    vocadb = vocadb_releases(info, titles)
    releases.extend(vocadb)
    if len(releases) < 2:
        releases.extend(deezer_releases(info, titles))

    def rank(g):
        named = any(t and (same_title(g['title'], t) or t.casefold() in g['title'].casefold()) for t in titles)
        comp = 'Compilation' in g.get('secondary', [])
        live_or_other = bool(set(g.get('secondary', [])) & {'Live', 'Remix', 'Karaoke'})
        am_rank = 2 if g.get('artist_match') is True else (1 if g.get('artist_match') is None else 0)
        return (am_rank, named, g.get('type') == 'Single', not comp, not live_or_other, g.get('score', 0))

    releases.sort(key=rank, reverse=True)
    releases = releases[:MAX_CANDIDATES]

    anime_jackets = [c for c in releases if c.get('anime_art')]
    regular_covers = [c for c in releases if not c.get('anime_art')]
    ordered = anime_jackets + posters + regular_covers
    return ordered[:MAX_CANDIDATES + len(posters)], []


# ---------- state ----------

def load_state():
    if os.path.exists(STATE):
        return json.load(open(STATE, encoding='utf-8'))
    return {}


def save_state(state):
    tmp = STATE + '.tmp'
    with open(tmp, 'w', encoding='utf-8') as f:
        json.dump(state, f, ensure_ascii=False, indent=1)
    os.replace(tmp, STATE)


def song_dir(d):
    return os.path.join(COVERS, d)


def existing_cover(d):
    for ext in IMAGE_EXTS:
        if os.path.exists(os.path.join(song_dir(d), 'cover' + ext)):
            return os.path.join(d, 'cover' + ext)
    return None


def remove_cover(d):
    for name in ['cover' + ext for ext in IMAGE_EXTS] + ['source.md']:
        p = os.path.join(song_dir(d), name)
        if os.path.exists(p):
            os.remove(p)


def tidy(d):
    """Drop the song's candidate previews, and its folder if that leaves it empty."""
    shutil.rmtree(os.path.join(song_dir(d), 'candidates'), ignore_errors=True)
    if os.path.isdir(song_dir(d)) and not os.listdir(song_dir(d)):
        os.rmdir(song_dir(d))


def cmd_search(a):
    catalog = json.load(open(CATALOG, encoding='utf-8'))
    state = load_state()
    songs = [s for s in catalog if (not a.song or s['dir'] == a.song) and (not a.cat or s.get('cat') == a.cat)]

    todo = []
    for entry in songs:
        d = entry['dir']
        if state.get(d) and not a.redo:
            continue
        have = existing_cover(d)
        if have and not a.redo:
            state[d] = {'song': song_info(entry), 'status': 'accepted', 'decided_by': 'existing file', 'file': have, 'candidates': []}
            continue
        todo.append(entry)
        if a.limit and len(todo) >= a.limit:
            break

    save_state(state)
    if not todo:
        print('searched 0 song(s) (all matching songs already searched)')
        return 0

    done = 0
    state_lock = threading.Lock()

    def search_one(entry):
        info = song_info(entry)
        cands, no_cover = candidates_for(info)
        return entry['dir'], info, cands, no_cover

    jobs = max(1, min(getattr(a, 'jobs', 6) or 6, 12))
    with concurrent.futures.ThreadPoolExecutor(max_workers=jobs) as ex:
        futures = {ex.submit(search_one, entry): entry['dir'] for entry in todo}
        for fut in concurrent.futures.as_completed(futures):
            d = futures[fut]
            try:
                d, info, cands, no_cover = fut.result()
            except Exception as e:
                print('%s: search failed (%s), will retry next run' % (d, e), file=sys.stderr)
                continue
            with state_lock:
                state[d] = {
                    'song': info,
                    'status': 'review' if cands else 'no_candidates',
                    'candidates': cands,
                    'no_cover': no_cover,
                }
                done += 1
                if done % 20 == 0:
                    save_state(state)
                print('[%d/%d] %-40s %d candidate(s)' % (done, len(todo), d[:40], len(cands)), flush=True)

    save_state(state)
    print('searched %d song(s)' % done)
    return 0


# ---------- review ----------

def task_text(d, s, thumbs=False):
    info = s['song']
    lines = [
        'SONG  %s' % d,
        '  title       %s' % info['title'],
        '  title (ja)  %s' % (info['title_ja'] or '-'),
        '  subtitle    %s' % (info['subtitle'] or '-'),
        '  subtitle ja %s' % (info['subtitle_ja'] or '-'),
        '  artist?     %s   (guessed from the subtitle)' % (info['artist_guess'] or '-'),
        '  category    %s' % info['category'],
        '',
        'CANDIDATES  (Taiko soundtracks for NAMCO Original songs; otherwise anime art first: anime-edition jackets, the anime poster, then regular covers)',
    ]
    cands = s['candidates']
    preview_paths = {}
    if thumbs and cands:
        with concurrent.futures.ThreadPoolExecutor(max_workers=min(len(cands), 6)) as ex:
            futs = {ex.submit(thumb, d, i, c): i for i, c in enumerate(cands, 1)}
            for f, i in futs.items():
                preview_paths[i] = f.result()

    for i, c in enumerate(cands, 1):
        if c.get('source') == 'anilist':
            lines.append('  %d. ANIME POSTER "%s"%s  [%s, %s]' % (i, c['title'], ' (%s)' % c['title_other'] if c.get('title_other') else '', c['format'], c.get('year') or '?'))
            lines.append('     found as: %s' % '; '.join(c['found_by']))
        elif c.get('taiko_ost'):
            lines.append('  %d. TAIKO SOUNDTRACK "%s"  [%s]' % (i, c['title'], c.get('date') or 'date unknown'))
            lines.append('     found as: %s' % '; '.join(c['found_by']))
        else:
            sec = (' + ' + ', '.join(c['secondary'])) if c.get('secondary') else ''
            am = {True: "yes", False: "NO", None: "unknown"}[c.get('artist_match')]
            ed = '  edition: %s%s' % (c['edition'], ' (ANIME EDITION)' if c.get('anime_art') else '') if c.get('edition') else ''
            art_disp = ('%s (%s)' % (c['artist'], c['artist_en'])) if c.get('artist_en') else (c.get('artist') or '?')
            lines.append('  %d. "%s"  by %s  [%s%s]  match %d%s' % (i, c['title'], art_disp, c.get('type', 'Album'), sec, c.get('score', 100), ed))
            lines.append("     same artist as the song's own recordings: %s" % am)
            lines.append('     found as: %s' % '; '.join(c['found_by']))
        lines.append('     cover: %s' % c['cover_250'])
        if thumbs:
            lines.append('     preview: %s' % preview_paths.get(i, '(could not fetch)'))
        if c.get('source') == 'anilist':
            lines.append('     anilist: %s' % c['anilist'])
        elif c.get('url'):
            lines.append('     %s: %s' % (c.get('source', 'source'), c['url']))
        elif c.get('release_group'):
            lines.append('     musicbrainz: https://musicbrainz.org/release-group/%s' % c['release_group'])
    if not cands:
        lines.append('  (none)')
    if s.get('no_cover'):
        lines += ['', 'ALSO FOUND, BUT THE ARCHIVE HAS NO COVER FOR THEM (cannot be chosen)']
        for c in s['no_cover']:
            am = {True: "same artist", False: "other artist", None: "artist unknown"}[c.get('artist_match')]
            lines.append('  - "%s"  by %s  [%s]  %s' % (c['title'], c['artist'] or '?', c['type'], am))
    lines += ['', 'DECIDE  (rules: covers/VERIFY.md)',
              '  python3 tools/covers.py accept %s N --note "why"' % sh(d),
              '  python3 tools/covers.py reject %s --reason "why"' % sh(d)]
    return '\n'.join(lines)


def sh(s):
    return "'%s'" % s.replace("'", "'\\''")


def thumb(d, i, c):
    folder = os.path.join(song_dir(d), 'candidates')
    os.makedirs(folder, exist_ok=True)
    path = os.path.join(folder, '%d.jpg' % i)
    if not os.path.exists(path):
        data = get(c['cover_250'], raw=True)
        if data and (data[:3] == b'\xff\xd8\xff' or data[:8] == b'\x89PNG\r\n\x1a\n'):
            open(path, 'wb').write(data)
        else:
            return '(could not fetch)'
    return path


def cmd_next(a):
    state = load_state()
    for d, s in state.items():
        if s['status'] == 'review':
            print(task_text(d, s, a.thumbs))
            return 0
    print('nothing waiting for review (run "search" for more songs)')
    return 1


def cmd_show(a):
    state = load_state()
    if a.dir not in state:
        sys.exit('%s: not searched yet (covers.py search --song %s)' % (a.dir, sh(a.dir)))
    print(task_text(a.dir, state[a.dir], a.thumbs))
    print('\nstatus: %s' % state[a.dir]['status'])


def rgb_only(path):
    """Godot can't read CMYK JPEGs (some print-scan album art is): rewrite those as RGB.
    Needs Pillow; without it the file is left alone and the game just skips that cover."""
    try:
        from PIL import Image
        with Image.open(path) as im:
            if im.mode not in ('CMYK', 'YCCK'):
                return
            im.convert('RGB').save(path, quality=92)
        print('%s: was CMYK, converted to RGB' % path)
    except ImportError:
        print('Pillow missing: %s may be CMYK, which the game cannot show' % path, file=sys.stderr)
    except Exception as e:
        print('%s: colour check failed (%s)' % (path, e), file=sys.stderr)


def accept_candidate(state, d, n, note):
    s = state.get(d)
    if not s or not s['candidates']:
        print('%s: no candidates' % d, file=sys.stderr)
        return False
    if not 1 <= n <= len(s['candidates']):
        print('candidate must be 1..%d' % len(s['candidates']), file=sys.stderr)
        return False
    c = s['candidates'][n - 1]
    data = get(c['cover_500'], raw=True)
    if not data and c.get('cover_250') and c['cover_250'] != c['cover_500']:
        data = get(c['cover_250'], raw=True)
    if data and data[:3] == b'\xff\xd8\xff':
        ext = '.jpg'
    elif data and data[:8] == b'\x89PNG\r\n\x1a\n':
        ext = '.png'
    else:
        print('%s: candidate %d did not download as valid image' % (d, n), file=sys.stderr)
        return False
    remove_cover(d)  # one cover per song
    os.makedirs(song_dir(d), exist_ok=True)
    path = os.path.join(song_dir(d), 'cover' + ext)
    open(path, 'wb').write(data)
    rgb_only(path)
    write_source(d, c, note)
    s.update(status='accepted', choice=n, file=os.path.join(d, 'cover' + ext), note=note or '', decided_at=time.strftime('%Y-%m-%d %H:%M'))
    save_state(state)
    tidy(d)
    print('saved covers/%s/cover%s' % (d, ext))
    return True


def reject_song(state, d, reason):
    s = state.get(d)
    if not s:
        print('%s: not searched yet' % d, file=sys.stderr)
        return
    s.update(status='rejected', reason=reason, decided_at=time.strftime('%Y-%m-%d %H:%M'))
    save_state(state)
    tidy(d)
    print('rejected %s: %s' % (d, reason))


def cmd_accept(a):
    state = load_state()
    if not accept_candidate(state, a.dir, a.n, a.note):
        sys.exit(1)


def cmd_reject(a):
    state = load_state()
    reject_song(state, a.dir, a.reason)


def cmd_undo(a):
    state = load_state()
    s = state.get(a.dir)
    if not s:
        sys.exit('%s: not searched yet' % a.dir)
    if s['status'] == 'accepted' and s.get('decided_by') != 'existing file':
        remove_cover(a.dir)
        tidy(a.dir)
    for k in ('choice', 'file', 'note', 'reason', 'decided_at'):
        s.pop(k, None)
    s['status'] = 'review' if s['candidates'] else 'no_candidates'
    save_state(state)
    print('%s is waiting for review again' % a.dir)


def write_source(d, c, note):
    """covers/<song>/source.md: where the cover came from."""
    src = c.get('source', 'caa')
    if src == 'anilist':
        lines = ['# Cover: %s' % d, '',
                 'Poster of the anime "%s" (%s, %s).' % (c['title'], c['format'], c.get('year') or '?'), '',
                 '- AniList: %s' % c['anilist'], '- Image: %s' % c['cover_500']]
    elif src == 'itunes':
        lines = [
            '# Cover: %s' % d, '',
            'Front cover of "%s" by %s (%s)%s.' % (c['title'], c.get('artist') or '?', c.get('type', 'Album'), ', edition: ' + c['edition'] if c.get('edition') else ''), '',
            '- iTunes Japan, collection %s (600 px): %s' % (c.get('cover_release', ''), c['cover_500']),
            '- Store page: %s' % (c.get('url') or ''),
        ]
    elif src == 'vocadb':
        lines = [
            '# Cover: %s' % d, '',
            'Front cover of "%s" by %s (%s).' % (c['title'], c.get('artist') or '?', c.get('type', 'Album')), '',
            '- VocaDB album %s: %s' % (c.get('cover_release', ''), c.get('url') or ''),
            '- Image: %s' % c['cover_500'],
        ]
    elif src == 'deezer':
        lines = [
            '# Cover: %s' % d, '',
            'Front cover of "%s" by %s (%s).' % (c['title'], c.get('artist') or '?', c.get('type', 'Album')), '',
            '- Deezer album %s (500 px): %s' % (c.get('cover_release', ''), c['cover_500']),
            '- Album page: %s' % (c.get('url') or ''),
        ]
    else:
        lines = [
            '# Cover: %s' % d, '',
            'Front cover of "%s" by %s (%s)%s.' % (c['title'], c.get('artist') or '?', c.get('type', 'Album'), ', edition: ' + c['edition'] if c.get('edition') else ''), '',
            '- Cover Art Archive, release %s (500 px): %s' % (c.get('cover_release', ''), c['cover_500']),
            '- MusicBrainz release group: https://musicbrainz.org/release-group/%s' % c.get('release_group', ''),
        ]
    if note:
        lines.append('- Reviewer note: %s' % note)
    open(os.path.join(song_dir(d), 'source.md'), 'w', encoding='utf-8').write('\n'.join(lines) + '\n')


def cmd_status(a):
    state = load_state()
    count = {}
    for s in state.values():
        count[s['status']] = count.get(s['status'], 0) + 1
    for k in ('review', 'accepted', 'rejected', 'no_candidates'):
        print('%-14s %d' % (k, count.get(k, 0)))
    print('%-14s %d' % ('searched', len(state)))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sp = p.add_subparsers(dest='cmd', required=True)
    s = sp.add_parser('search'); s.add_argument('--cat'); s.add_argument('--song'); s.add_argument('--limit', type=int); s.add_argument('--jobs', type=int, default=6); s.add_argument('--redo', action='store_true')
    s = sp.add_parser('next'); s.add_argument('--thumbs', action='store_true')
    s = sp.add_parser('show'); s.add_argument('dir'); s.add_argument('--thumbs', action='store_true')
    s = sp.add_parser('accept'); s.add_argument('dir'); s.add_argument('n', type=int); s.add_argument('--note')
    s = sp.add_parser('reject'); s.add_argument('dir'); s.add_argument('--reason', required=True)
    s = sp.add_parser('undo'); s.add_argument('dir')
    sp.add_parser('status')
    a = p.parse_args()
    sys.exit({'search': cmd_search, 'next': cmd_next, 'show': cmd_show, 'accept': cmd_accept,
              'reject': cmd_reject, 'undo': cmd_undo, 'status': cmd_status}[a.cmd](a) or 0)


if __name__ == '__main__':
    main()
