import { Router } from 'express';
import { requireAuth } from '../middleware/auth.js';
export function createReportsRouter(store, sessionManager, reportGenerator) {
    const router = Router();
    const auth = requireAuth(sessionManager);
    router.get('/', auth, (_req, res) => {
        res.json({ reports: store.db.reports });
    });
    router.post('/generate', auth, async (req, res) => {
        const { sprint_id, audience_type, project_key } = req.body;
        const report = await reportGenerator.generateReport(req.currentUser, {
            sprintId: sprint_id || 'sprint-14',
            audienceType: audience_type || 'Executive',
            projectKey: project_key || 'PROJ',
        });
        res.json({ report });
    });
    router.put('/:reportId', auth, (req, res) => {
        const report = store.db.reports.find((r) => r.report_id === req.params.reportId);
        if (!report) {
            res.status(404).json({ error: 'Report not found.' });
            return;
        }
        const { markdown_content, title } = req.body;
        if (title)
            report.title = title;
        if (markdown_content)
            report.markdown_content = markdown_content;
        store.save();
        res.json({ report });
    });
    return router;
}
