export class Logger {
    service;
    constructor(service = 'verivoice-backend') {
        this.service = service;
    }
    log(level, message, meta) {
        const payload = {
            timestamp: new Date().toISOString(),
            level,
            service: this.service,
            message,
            ...meta,
        };
        if (process.env.NODE_ENV === 'production') {
            console.log(JSON.stringify(payload));
        }
        else {
            const color = level === 'error'
                ? '\x1b[31m'
                : level === 'warn'
                    ? '\x1b[33m'
                    : level === 'debug'
                        ? '\x1b[34m'
                        : '\x1b[32m';
            console.log(`${color}[${payload.timestamp}] [${level.toUpperCase()}]\x1b[0m ${message}`, meta ? meta : '');
        }
    }
    info(message, meta) {
        this.log('info', message, meta);
    }
    warn(message, meta) {
        this.log('warn', message, meta);
    }
    error(message, meta) {
        this.log('error', message, meta);
    }
    debug(message, meta) {
        this.log('debug', message, meta);
    }
}
export const logger = new Logger();
