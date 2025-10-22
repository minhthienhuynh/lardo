#!/usr/bin/env node

// Docker Compose Helper Script
// Usage: node docker-compose.js <command> <SERVICE...> [OPTIONS]
// Examples:
//   node docker-compose.js up caddy laravel -d
//   node docker-compose.js down laravel
//   node docker-compose.js logs laravel --tail 100

const { execSync } = require('child_process');

const args = process.argv.slice(2);

// Colors and formatting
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

// Logging function
const log = (type, msg) => {
    const icons = { error: '❌', info: 'ℹ️', warning: '⚠️', cmd: '🚀' };
    const colors = { error: c.red, info: c.cyan, warning: c.yellow, cmd: c.magenta };
    console.log(`${colors[type]}${icons[type]} ${msg}${c.r}`);
};

// Check arguments
if (args.length < 2) {
    console.log(`${c.b}${c.blue}🐳 Docker Compose Helper${c.r}\n`);
    log('error', 'Invalid syntax');
    console.log(`${c.b}Usage:${c.r} ${c.cyan}npm run <command> <SERVICE...> [OPTIONS]${c.r}\n`);
    console.log(`${c.b}Examples:${c.r}`);
    console.log(`  ${c.green}npm run up -- caddy laravel -d${c.r}`);
    console.log(`  ${c.green}npm run down laravel${c.r}`);
    process.exit(1);
}

const command = args[0];

// Handle exec command separately
if (command === 'exec') {
    const { spawnSync } = require('child_process');
    const path = require('path');

    const execScript = path.join(__dirname, 'docker-compose-exec.js');
    const execArgs = args.slice(1);

    const result = spawnSync('node', [execScript, ...execArgs], {stdio: 'inherit'});
    process.exit(result.status || 0);
}

// Parse arguments into services and options
const services = [];
const options = [];
let i = 1;

if (args[i]?.startsWith('-')) {
    log('error', 'First argument must be a service name');
    log('warning', 'Order: <command> <SERVICE...> [OPTIONS]');
    process.exit(1);
}

while (i < args.length && !args[i].startsWith('-')) services.push(args[i++]);
while (i < args.length) {
    const current = args[i];
    const next = args[i + 1];

    if (!next || next.startsWith('-')) {
        options.push(current);
        i++;
    } else {
        options.push(`${current} ${next}`);
        i += 2;
    }
}

// Validate we have at least one service
if (!services.length) {
    log('error', 'At least 1 service required');
    process.exit(1);
}

// Build file arguments
const fileArgs = services.flatMap(s => ['-f', `compose.${s}.yml`]);

// Build the docker compose command
const dockerCmd = ['docker compose', ...fileArgs, command, ...options, ...services].join(' ');

// Display information
console.log(`\n${c.b}═══════════════════════════════════════${c.r}`);
if (options.length) log('info', `Options: ${c.b}${options.join(', ')}${c.r}`);
log('info', `Services: ${c.b}${services.join(', ')}${c.r}`);
log('cmd', dockerCmd);
console.log(`${c.b}═══════════════════════════════════════${c.r}\n`);

// Execute the command
try {
    execSync(dockerCmd, { stdio: 'inherit' });
    console.log(`\n${c.green}✨ Success!${c.r}`);
} catch (error) {
    console.log(`\n${c.red}💥 Failed: ${error.status || 1}${c.r}`);
    process.exit(error.status || 1);
}
