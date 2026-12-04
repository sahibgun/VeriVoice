import { Router } from 'express';
import { VeriVoiceStore } from '../data/store.js';
import { AuthenticatedRequest, requireAuth, SessionManager } from '../middleware/auth.js';
import { ReportGenerator } from '../services/reportGenerator.js';
import { AudienceType } from '../types/models.js';

export function createReportsRouter(
  store: VeriVoiceStore,
  sessionManager: SessionManager,
  reportGenerator: ReportGenerator,
): Router {
  const router = Router();
  const auth = requireAuth(sessionManager);

  router.get('/', auth, (_req, res) => {
    res.json({ reports: store.db.reports });
  });

  router.post('/generate', auth, async (req: AuthenticatedRequest, res) => {
    const { sprint_id, audience_type, project_key } = req.body as {
      sprint_id?: string;
      audience_type?: AudienceType;
      project_key?: string;
    };
    const report = await reportGenerator.generateReport(req.currentUser!, {
      sprintId: sprint_id || 'sprint-14',
      audienceType: audience_type || 'Executive',
      projectKey: project_key || 'PROJ',
    });
    res.json({ report });
  });

  router.put('/:reportId', auth, (req: AuthenticatedRequest, res) => {
    const report = store.db.reports.find((r) => r.report_id === req.params.reportId);
    if (!report) {
      res.status(404).json({ error: 'Report not found.' });
      return;
    }
    const { markdown_content, title } = req.body as {
      markdown_content?: string;
      title?: string;
    };
    if (title) report.title = title;
    if (markdown_content) report.markdown_content = markdown_content;
    store.save();
    res.json({ report });
  });

  return router;
}
