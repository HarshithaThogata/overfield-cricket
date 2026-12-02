import { optional, reject, required } from './account-auth.mjs';

function choice(value, choices, label) {
  if (!choices.includes(value)) reject(400, `Choose a valid ${label}.`);
  return value;
}

function date(data) {
  const value = required(data, 'date', 10);
  const instant = new Date(`${value}T00:00:00Z`);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value) ||
      Number.isNaN(instant.valueOf()) ||
      instant.toISOString().slice(0, 10) !== value) {
    reject(400, 'Enter a valid date as YYYY-MM-DD.');
  }
  return value;
}

function httpsLink(data, key, label) {
  const value = optional(data, key, 400);
  if (!value) return '';
  let link;
  try { link = new URL(value); } catch { reject(400, `Enter a valid HTTPS ${label} link.`); }
  if (link.protocol !== 'https:' || link.username || link.password) {
    reject(400, `Enter a valid HTTPS ${label} link.`);
  }
  return link.href;
}

function tournamentFields(data) {
  const matchDate = date(data);
  const deadline = data.deadline ? date({ date: data.deadline }) : null;
  if (deadline && deadline > matchDate) reject(400, 'The deadline cannot be after the tournament date.');
  const capacity = data.capacity == null || data.capacity === '' ? null : Number(data.capacity);
  if (capacity !== null && (!Number.isInteger(capacity) || capacity < 1 || capacity > 999)) {
    reject(400, 'Enter a team limit between 1 and 999.');
  }
  return [
    required(data,'name',100), required(data,'city',80),
    required(data,'venue',120), required(data,'format',40), matchDate,
    required(data,'details',1200), httpsLink(data, 'source', 'source'), deadline, capacity,
  ];
}

function score(data, key) {
  const value = optional(data, key, 30);
  if (!value) return '';
  if (!/^\d{1,4}\/(?:10|[0-9])(?: \((?:100|[0-9]{1,2})(?:\.[0-5])? ov\))?$/.test(value)) {
    reject(400, 'Enter a score such as 145/4 or 145/4 (18.2 ov).');
  }
  return value;
}

function matchDetails(data) {
  const home = required(data, 'home', 80);
  const away = required(data, 'away', 80);
  if (home.toLowerCase() === away.toLowerCase()) reject(400, 'Enter two different teams.');
  const startTime = optional(data, 'start_time', 5);
  if (startTime && !/^(?:[01][0-9]|2[0-3]):[0-5][0-9]$/.test(startTime)) {
    reject(400, 'Enter a venue-local start time in 24-hour HH:MM format.');
  }
  const coordinates = optional(data, 'coordinates', 60);
  if (coordinates) {
    const parts = coordinates.split(',').map(part => part.trim());
    const decimal = /^[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?$/;
    if (parts.length !== 2 || parts.some(part => !decimal.test(part)) ||
        Math.abs(Number(parts[0])) > 90 || Math.abs(Number(parts[1])) > 180) {
      reject(400, 'Enter valid venue latitude and longitude.');
    }
  }
  return [required(data,'city',80), required(data,'venue',120), home, away, date(data), startTime, coordinates, httpsLink(data, 'stream_url', 'stream')];
}

function applicationState(event, today = new Date().toISOString().slice(0, 10)) {
  if (event.status !== 'open') return 'closed';
  if (event.deadline && event.deadline < today) return 'deadline';
  if (event.capacity !== null && event.accepted_count >= event.capacity) return 'full';
  return 'open';
}

function teamResults(matches) {
  const teams = new Map();
  for (const { home, away, outcome } of matches) {
    for (const name of [home, away]) {
      const key = name.toLowerCase();
      if (!teams.has(key)) {
        teams.set(key, { team: name, matches: 0, wins: 0, losses: 0, ties: 0, no_results: 0 });
      }
      const record = teams.get(key);
      record.matches += 1;
      if (outcome === 'tie') record.ties += 1;
      else if (outcome === 'no_result') record.no_results += 1;
      else if ((outcome === 'home_win' ? home : away) === name) record.wins += 1;
      else record.losses += 1;
    }
  }
  return [...teams.values()].sort((first, second) => first.team.localeCompare(second.team));
}

export { choice, tournamentFields, matchDetails, score, applicationState, teamResults };
