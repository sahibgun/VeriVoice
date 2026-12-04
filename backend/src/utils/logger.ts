export type LogLevel = 'info' | 'warn' | 'error' | 'debug';

export interface StructuredLog {
  timestamp: string;
  level: LogLevel;
  service: string;
  message: string;
  correlationId?: string;
  [key: string]: unknown;
}

export class Logger {
  constructor(private service: string = 'verivoice-backend') {}

  private log(level: LogLevel, message: string, meta?: Record<string, unknown>) {
    const payload: StructuredLog = {
      timestamp: new Date().toISOString(),
      level,
      service: this.service,
      message,
      ...meta,
    };
    if (process.env.NODE_ENV === 'production') {
      console.log(JSON.stringify(payload));
    } else {
      const color =
        level === 'error'
          ? '\x1b[31m'
          : level === 'warn'
            ? '\x1b[33m'
            : level === 'debug'
              ? '\x1b[34m'
              : '\x1b[32m';
      console.log(`${color}[${payload.timestamp}] [${level.toUpperCase()}]\x1b[0m ${message}`, meta ? meta : '');
    }
  }

  public info(message: string, meta?: Record<string, unknown>) {
    this.log('info', message, meta);
  }

  public warn(message: string, meta?: Record<string, unknown>) {
    this.log('warn', message, meta);
  }

  public error(message: string, meta?: Record<string, unknown>) {
    this.log('error', message, meta);
  }

  public debug(message: string, meta?: Record<string, unknown>) {
    this.log('debug', message, meta);
  }
}

export const logger = new Logger();
