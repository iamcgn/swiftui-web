// A stand-in for the Hacker News APIs Ember reads (hacker-news.firebaseio.com and
// hn.algolia.com), served by Playwright's router, for runners where the live API can time out
// (GitHub's Linux machines, the split browser job). The answers keep the live API's shapes, so
// the app decodes them through its own models: six feeds of thirty stories each, every story
// three hours old with three comments, a user, the comment tree, and search hits. Values are
// made up and fixed; the Ember probe asserts shapes, not values (see its notes).
const now = () => Math.floor(Date.now() / 1000);
const feeds = { topstories: 41000000, newstories: 42000000, beststories: 43000000, askstories: 44000000, showstories: 45000000, jobstories: 46000000 };
const words = ['Swift', 'WebAssembly', 'browsers', 'compilers', 'layout', 'type checking', 'networking', 'databases', 'fonts', 'accessibility'];
const cors = { 'access-control-allow-origin': '*', 'content-type': 'application/json' };
const story = (id) => {
  const n = id % 1000, f = Math.floor(id / 1e6) % 10;   // f: which feed, so each feed's rows differ
  return {
    id, type: 'story', by: `writer${n % 17}`, time: now() - 3 * 3600 - n * 30,
    title: `Notes on ${words[(n + f) % words.length]} from issue ${f * 100 + n + 1} of a weekly letter`,
    url: `https://example.com/articles/${id}`, score: 120 + (n * 7) % 300, descendants: 3,
    kids: [id * 10 + 1, id * 10 + 2, id * 10 + 3],
  };
};
const comment = (id, parent, depth) => ({
  id, created_at_i: now() - 2 * 3600, type: 'comment', author: `reader${id % 13}`,
  text: `<p>Comment ${id % 10} on this story. It has <i>some</i> markup and a <a href="https://example.com">link</a>.</p>`,
  parent_id: parent, points: null, children: depth < 1 ? [comment(id * 10 + 1, id, depth + 1)] : [],
});
const json = (route, body) => route.fulfill({ status: 200, headers: cors, body: JSON.stringify(body) });
export async function installFakeHackerNews(page) {
  await page.route(/hacker-news\.firebaseio\.com\/v0\//, async route => {
    const path = new URL(route.request().url()).pathname.replace(/^\/v0\//, '');
    const feed = path.match(/^(\w+stories)\.json$/);
    if (feed && feeds[feed[1]]) return json(route, Array.from({ length: 30 }, (_, i) => feeds[feed[1]] + i));
    const item = path.match(/^item\/(\d+)\.json$/);
    if (item) {
      const id = Number(item[1]);
      if (id < 1e8) return json(route, story(id));
      return json(route, { id, type: 'comment', by: `reader${id % 13}`, time: now() - 2 * 3600, parent: Math.floor(id / 10), text: `Comment ${id % 10} on this story.` });
    }
    const user = path.match(/^user\/([^/]+)\.json$/);
    if (user) return json(route, { id: decodeURIComponent(user[1]), created: now() - 400 * 86400, karma: 1234, about: 'A reader.', submitted: [] });
    return json(route, null);
  });
  await page.route(/hn\.algolia\.com\/api\/v1\//, async route => {
    const u = new URL(route.request().url());
    const item = u.pathname.match(/\/items\/(\d+)$/);
    if (item) {
      const s = story(Number(item[1]));
      return json(route, { id: s.id, created_at_i: s.time, type: 'story', author: s.by, title: s.title, url: s.url, points: s.score, children: s.kids.map(k => comment(k, s.id, 0)) });
    }
    if (/\/search(_by_date)?$/.test(u.pathname)) {
      const query = u.searchParams.get('query') || 'swift';
      const comments = (u.searchParams.get('tags') || '').includes('comment');
      const hits = Array.from({ length: 20 }, (_, i) => {
        const s = story(47000000 + i);
        return comments
          ? { objectID: String(s.id * 10 + 1), comment_text: `A comment about ${query}.`, author: s.by, story_id: s.id, story_title: s.title, created_at_i: s.time }
          : { objectID: String(s.id), title: `${s.title} (${query})`, url: s.url, author: s.by, points: s.score, num_comments: 3, created_at_i: s.time };
      });
      return json(route, { hits, page: Number(u.searchParams.get('page') || 0), nbPages: 1, hitsPerPage: 20, nbHits: hits.length, query });
    }
    return json(route, { hits: [] });
  });
}
