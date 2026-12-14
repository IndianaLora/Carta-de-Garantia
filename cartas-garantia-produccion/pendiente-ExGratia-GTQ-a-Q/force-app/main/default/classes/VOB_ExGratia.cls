/**
 * RF-05 — Generación de Documento Ex Gratia.
 *
 * Campos exactamente como los define el requerimiento.
 *
 * AUTOCOMPLETADOS desde Salesforce (el Flow puede sobrescribirlos):
 *   numeroDePoliza, contratante, nombreDelAsegurado,
 *   fechaEmisionNotificacion, numeroDeCaso, numeroDeReclamo, agente
 *
 * CAPTURADOS en el formulario:
 *   sumaPagoExGratia (Monto Pago Ex Gratia), moneda, fundamentoDeLaDecision
 *
 * BR04 / FR10: el documento muestra la moneda registrada seguida del monto
 * (por ejemplo "USD 10,000" o "Q 10,000") en lugar de "Q" fijo.
 */
public with sharing class VOB_ExGratia {

    // ------------------------------------------------------------------
    // Entrada
    // ------------------------------------------------------------------
    public class Request {

        @InvocableVariable(label='Id del Caso' required=true
                           description='Record Id del caso de reclamo')
        public Id idDelCaso;

        // ---------- capturados en el formulario ----------
        @InvocableVariable(label='Monto Pago Ex Gratia' required=true
                           description='Valor aprobado para el pago ex gratia')
        public Decimal sumaPagoExGratia;

        @InvocableVariable(label='Moneda'
                           description='Obligatorio. Moneda del pago tal como se mostrará en la carta (ej. USD, Q)')
        public String moneda;

        @InvocableVariable(label='Fundamento de la decisión'
                           description='Texto libre con las razones de la decisión')
        public String fundamentoDeLaDecision;

        @InvocableVariable(label='Llave del fundamento'
                           description='Salida de "VOB - Guardar Fundamento de la Decisión". Úsela siempre: permite fundamentos largos')
        public String llaveFundamento;

        // ---------- autocompletados (dejar vacío para usar el del caso) ----------
        @InvocableVariable(label='Número de póliza'
                           description='Vacío = Insurance Policy del caso')
        public String numeroDePoliza;

        @InvocableVariable(label='Contratante'
                           description='Vacío = cuenta asociada al caso')
        public String contratante;

        @InvocableVariable(label='Nombre del asegurado'
                           description='Vacío = titular de la Insurance Policy')
        public String nombreDelAsegurado;

        @InvocableVariable(label='Número de caso'
                           description='Vacío = Case Number')
        public String numeroDeCaso;

        @InvocableVariable(label='Número de reclamo'
                           description='Vacío = Agency Claim Number del caso')
        public String numeroDeReclamo;

        @InvocableVariable(label='Agente'
                           description='Vacío = Agent Name / Agent Number del caso')
        public String agente;

        @InvocableVariable(label='Fecha de emisión de la notificación'
                           description='Vacío = fecha de hoy')
        public Date fechaEmisionNotificacion;
    }

    // ------------------------------------------------------------------
    // Salida
    // ------------------------------------------------------------------
    public class Response {

        @InvocableVariable(label='URL del PDF'
                           description='Link de la vista previa del documento')
        public String urlDelPdf;

        @InvocableVariable(label='Se adjuntó al caso'
                           description='true si el PDF quedó guardado en el expediente')
        public Boolean seAdjuntoAlCaso;

        @InvocableVariable(label='Mensaje de error'
                           description='Vacío si todo salió bien')
        public String mensajeDeError;
    }

    // ------------------------------------------------------------------
    // Acción
    // ------------------------------------------------------------------
    @InvocableMethod(label='VOB - Generar Documento Ex Gratia'
                     description='RF-05. Autocompleta desde el caso y genera el PDF')
    public static List<Response> generar(List<Request> peticiones) {

        List<Response> resultados = new List<Response>();

        Set<Id> idsDeCasos = new Set<Id>();
        for (Request r : peticiones) { idsDeCasos.add(r.idDelCaso); }

        Map<Id, Case> casosPorId = new Map<Id, Case>([
            SELECT Id, CaseNumber,
                   Agency_Claim_Number__c,
                   Agent_Name__c, Agent_Number__c,
                   Numero_de_Poliza__c,
                   Insured_Name__c,
                   Account.Name,
                   Insurance_Policy__r.Name,
                   Insurance_Policy__r.NameInsured.Name
            FROM Case
            WHERE Id IN :idsDeCasos
        ]);

        for (Request r : peticiones) {

            Response res = new Response();
            Case caso = casosPorId.get(r.idDelCaso);

            if (caso == null) {
                res.mensajeDeError = 'No se encontró el caso ' + r.idDelCaso;
                res.seAdjuntoAlCaso = false;
                resultados.add(res);
                continue;
            }

            if (r.sumaPagoExGratia == null) {
                res.mensajeDeError = 'La suma del pago ex gratia es obligatoria.';
                res.seAdjuntoAlCaso = false;
                resultados.add(res);
                continue;
            }

            if (String.isBlank(r.moneda)) {
                res.mensajeDeError = 'La moneda del pago ex gratia es obligatoria.';
                res.seAdjuntoAlCaso = false;
                resultados.add(res);
                continue;
            }

            PageReference pdf = Page.VOB_Carta_ExGratia_GT;
            Map<String, String> p = pdf.getParameters();

            // Autocompletados: gana el Flow, si no el caso.
            p.put('policyNo',        valor(r.numeroDePoliza,     polizaDelCaso(caso)));
            p.put('policyHolder',    valor(r.contratante,         caso.Account != null ? caso.Account.Name : null));
            p.put('insuredName',     valor(r.nombreDelAsegurado,  aseguradoDelCaso(caso)));
            p.put('claimCaseNumber', valor(r.numeroDeCaso,        caso.CaseNumber));
            p.put('claimNumber',     valor(r.numeroDeReclamo,     caso.Agency_Claim_Number__c));
            p.put('agentName',       valor(r.agente,              agenteDelCaso(caso)));

            Date fechaEmision = r.fechaEmisionNotificacion == null
                              ? Date.today()
                              : r.fechaEmisionNotificacion;
            p.put('notificationDate', fechaLarga(fechaEmision));
            p.put('letterDate',       fechaLarga(fechaEmision));

            // Capturados en el formulario.
            p.put('exGratiaAmount', montoConMoneda(r.moneda, r.sumaPagoExGratia));
            // Fundamento: si viene la llave (guardado antes, en otro paso del Flow), la página lo
            // lee de la caché y no hay límite de largo. Sin llave, va en la URL (máx. ~4,000 caracteres).
            if (String.isNotBlank(r.llaveFundamento)) {
                if (!VOB_CartaFundamento.existe(r.llaveFundamento)) {
                    res.mensajeDeError = 'El fundamento de la decisión ya no está disponible (venció o no se guardó). '
                                       + 'Vuelva a iniciar la generación de la carta.';
                    res.seAdjuntoAlCaso = false;
                    resultados.add(res);
                    continue;
                }
                p.put('decisionKey', r.llaveFundamento.trim());
            } else {
                p.put('decisionBasis', conSaltosDeLinea(r.fundamentoDeLaDecision));
            }

            res.urlDelPdf = pdf.getUrl();

            String error = VOB_CartaPdfService.attach(
                'VOB_Carta_ExGratia_GT', r.idDelCaso, p, 'Ex Gratia');

            res.seAdjuntoAlCaso = (error == null);
            res.mensajeDeError  = error;

            resultados.add(res);
        }

        return resultados;
    }

    // ------------------------------------------------------------------
    // Fuentes del caso
    // ------------------------------------------------------------------
    private static String polizaDelCaso(Case caso) {
        if (caso.Insurance_Policy__r != null
            && String.isNotBlank(caso.Insurance_Policy__r.Name)) {
            return caso.Insurance_Policy__r.Name;
        }
        return caso.Numero_de_Poliza__c;
    }

    private static String aseguradoDelCaso(Case caso) {
        if (caso.Insurance_Policy__r != null
            && caso.Insurance_Policy__r.NameInsured != null
            && String.isNotBlank(caso.Insurance_Policy__r.NameInsured.Name)) {
            return caso.Insurance_Policy__r.NameInsured.Name;
        }
        return caso.Insured_Name__c;
    }

    private static String agenteDelCaso(Case caso) {
        if (String.isNotBlank(caso.Agent_Name__c))   { return caso.Agent_Name__c;   }
        if (String.isNotBlank(caso.Agent_Number__c)) { return caso.Agent_Number__c; }
        return null;
    }

    // ------------------------------------------------------------------
    // Utilidades
    // ------------------------------------------------------------------
    /** Gana el valor del Flow; si viene vacío, el del caso; si no, guion. */
    private static String valor(String desdeFlow, String desdeCaso) {
        if (String.isNotBlank(desdeFlow)) { return desdeFlow; }
        if (String.isNotBlank(desdeCaso)) { return desdeCaso; }
        return '-';
    }

    /**
     * Conserva los saltos de línea que el usuario escribe en el Flow.
     * - Codifica los caracteres especiales de HTML (& < > "), así cualquier HTML escrito
     *   por el usuario se muestra como texto. Las tildes y la ñ se dejan tal cual.
     * - Cada línea va en su propio bloque <div>: así el texto justificado no estira la
     *   última línea de cada párrafo. Las líneas vacías se conservan como espacio.
     */
    private static String conSaltosDeLinea(String texto) {
        if (String.isBlank(texto)) { return ''; }
        String seguro = texto.replace('&', '&amp;')
                             .replace('<', '&lt;')
                             .replace('>', '&gt;')
                             .replace('"', '&quot;');
        List<String> bloques = new List<String>();
        for (String linea : seguro.replace('\r\n', '\n').replace('\r', '\n').split('\n', -1)) {
            bloques.add(String.isBlank(linea) ? '<div>&#160;</div>' : '<div>' + linea + '</div>');
        }
        return String.join(bloques, '');
    }

    /** Moneda registrada + monto: "USD 10,000" o "Q 18,500.5" */
    private static String montoConMoneda(String moneda, Decimal monto) {
        if (monto == null) { return '-'; }
        return monedaParaCarta(moneda) + ' ' + monto.setScale(2).format();
    }

    /**
     * Moneda tal como se imprime en la carta: el código del picklist, salvo el quetzal,
     * que se muestra como "Q" (requerimiento: "Q 10,000").
     */
    private static String monedaParaCarta(String moneda) {
        if (String.isBlank(moneda)) { return ''; }
        String codigo = moneda.trim();
        return codigo.equalsIgnoreCase('GTQ') ? 'Q' : codigo;
    }

    /** 29 de octubre de 2026 */
    private static String fechaLarga(Date d) {
        if (d == null) { return '-'; }
        List<String> meses = new List<String>{
            'enero','febrero','marzo','abril','mayo','junio',
            'julio','agosto','septiembre','octubre','noviembre','diciembre'
        };
        return d.day() + ' de ' + meses[d.month() - 1] + ' de ' + d.year();
    }
}
