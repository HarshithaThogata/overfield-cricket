import { optional, reject } from '../account-auth.mjs';
import { coachPrompt, model } from '../cloud-coach.mjs';
import { choice } from '../cricket-rules.mjs';

const personalLimit = 5;
const appLimit = 60;

export async function askCoach(database, ai, userId, data) {
  if (!ai) reject(503, 'Online AI Coach is unavailable. Try a suggested drill.');
  const focus = choice(data.focus, ['batting', 'bowling'], 'practice focus');
  const question = optional(data, 'question', 400);
  const day = new Date().toISOString().slice(0, 10);
  const [, result] = await database.batch([
    database.prepare('DELETE FROM coach_requests WHERE request_day < ?').bind(day),
    // An individual request must pass both caps in the same database write.
    database.prepare(`
      INSERT INTO coach_requests(request_day,user_id,requests)
      SELECT ?,?,1 WHERE (
        SELECT COALESCE(SUM(requests),0) FROM coach_requests WHERE request_day=?
      ) < ?
      ON CONFLICT(request_day,user_id) DO UPDATE SET requests=requests+1
      WHERE requests < ?
    `).bind(day, userId, day, appLimit, personalLimit),
  ]);
  if (!result.meta.changes) {
    reject(429, 'AI Coach has reached its free daily limit. Try a suggested drill or come back tomorrow.');
  }
  let answer;
  try {
    const result = await ai.run(model, coachPrompt({ focus, question }));
    answer = typeof result?.response === 'string' ? result.response.trim() : '';
  } catch (error) {
    if (error?.status === 429) {
      reject(429, 'Online AI Coach is at capacity. Try again later or use a suggested drill.');
    }
  }
  if (!answer) reject(503, 'Online AI Coach could not reply. Try again or use a suggested drill.');
  return { answer };
}
