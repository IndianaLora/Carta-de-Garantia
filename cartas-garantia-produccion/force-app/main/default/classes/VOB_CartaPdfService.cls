/**
 * Genera el PDF de una carta y lo adjunta al Case.
 *
 * IMPORTANTE: se ejecuta de forma SÍNCRONA, a propósito.
 * getContentAsPDF() no funciona en Apex asíncrono (Queueable, @future,
 * Batch, Scheduled) ni en triggers. Tampoco funciona si en la misma
 * transacción ya hubo DML, por eso la acción del Flow debe ir ANTES
 * de cualquier elemento Create/Update Records.
 *
 * Devuelve null si todo salió bien, o el mensaje de error.
 */
public with sharing class VOB_CartaPdfService {

    public static String attach(String pageName,
                                Id caseId,
                                Map<String, String> params,
                                String docTitle) {

        Blob pdfBody;

        // ---------- 1. Render ----------
        try {
            PageReference pdfPage = new PageReference('/apex/' + pageName);
            pdfPage.setRedirect(false);

            for (String key : params.keySet()) {
                String v = params.get(key);
                pdfPage.getParameters().put(key, v == null ? '' : v);
            }

            // En contexto de test getContentAsPDF() no está disponible.
            pdfBody = Test.isRunningTest()
                        ? Blob.valueOf('TEST')
                        : pdfPage.getContentAsPDF();

        } catch (Exception e) {
            return 'No se pudo generar el PDF (' + pageName + '): ' + e.getMessage();
        }

        if (pdfBody == null || pdfBody.size() == 0) {
            return 'El PDF se generó vacío. Revise la página ' + pageName + '.';
        }

        // ---------- 2. Adjuntar al Case ----------
        try {
            // Carta Reclamos - Carta Negatoria - 26-10-2026.pdf
            String fecha    = Datetime.now().format('dd-MM-yyyy');
            String fileName = 'Carta Reclamos - ' + docTitle + ' - ' + fecha + '.pdf';

            ContentVersion cv = new ContentVersion(
                Title                  = fileName,
                PathOnClient           = fileName,
                VersionData            = pdfBody,
                FirstPublishLocationId = caseId
            );
            insert cv;

            return null;

        } catch (Exception e) {
            return 'El PDF se generó pero no se pudo adjuntar al caso: ' + e.getMessage();
        }
    }
}