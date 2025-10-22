#!/usr/bin/env node
const { execSync } = require('child_process');

const args = process.argv.slice(2);

const c = {
    r: '\x1b[0m',
    b: '\x1b[1m',
    red: '\x1b[31m',
    green: '\x1b[32m',
    yellow: '\x1b[33m',
    blue: '\x1b[34m',
    magenta: '\x1b[35m',
    cyan: '\x1b[36m'
};

const log = (type, msg) => {
    const icons = { error: '❌', info: 'ℹ️', warning: '⚠️', cmd: '🚀' };
    const colors = { error: c.red, info: c.cyan, warning: c.yellow, cmd: c.magenta };
    console.log(`${colors[type]}${icons[type]} ${msg}${c.r}`);
};

if (args.length < 2) {
    console.log(`${c.b}${c.blue}🐳 Docker Compose Exec Helper${c.r}\n`);
    log('error', 'Invalid syntax');
    console.log(`${c.b}Usage:${c.r} ${c.cyan}npm run exec [OPTIONS] <SERVICE> <COMMAND> [ARGS...]${c.r}\n`);
    console.log(`${c.b}Examples:${c.r}`);
    console.log(`  ${c.green}npm run exec laravel bash${c.r}`);
    console.log(`  ${c.green}npm run exec -- laravel php -v${c.r}`);
    process.exit(1);
}

const noVal = new Set(['-d', '--detach', '-it', '-i', '--interactive', '-t', '--tty', '-T', '--no-tty', '--privileged']);
const hasVal = new Set(['-e', '--env', '-u', '--user', '-w', '--workdir', '--index']);

const options = [];
let i = 0;

while (i < args.length && args[i].startsWith('-')) {
    const current = args[i];
    const next = args[i + 1];

    if (noVal.has(current)) {
        options.push(current);
        i++;
    } else if (hasVal.has(current)) {
        if (!next || next.startsWith('-')) {
            log('error', `${current} requires a value`);
            process.exit(1);
        }
        options.push(`${current} ${next}`);
        i += 2;
    } else {
        log('error', `Unknown flag: ${current}`);
        process.exit(1);
    }
}

const service = args[i++];
const innerCommand = args.slice(i);

if (!service || !innerCommand.length) {
    log('error', 'Missing SERVICE or COMMAND');
    process.exit(1);
}

const dockerCmd = ['docker compose', `-f compose.${service}.yml`, 'exec', ...options, service, ...innerCommand].join(' ');

console.log(`\n${c.b}═══════════════════════════════════════${c.r}`);
if (options.length) log('info', `Options: ${c.b}${options.join(', ')}${c.r}`);
log('info', `Service: ${c.b}${service}${c.r}`);
log('info', `Command: ${c.b}${innerCommand.join(' ')}${c.r}`);
log('cmd', dockerCmd);
console.log(`${c.b}═══════════════════════════════════════${c.r}\n`);

try {
    execSync(dockerCmd, { stdio: 'inherit' });
    console.log(`\n${c.green}✨ Success!${c.r}`);
} catch (error) {
    console.log(`\n${c.red}💥 Failed: ${error.status || 1}${c.r}`);
    process.exit(error.status || 1);
}
