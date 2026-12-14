/**
 * RF-04 — Generación de Finiquito de Indemnización.
 *
 * Campos exactamente como los define el requerimiento.
 *
 * AUTOCOMPLETADOS desde Salesforce (el Flow puede sobrescribirlos):
 *   numeroDePoliza, contratante, nombreDelAsegurado,
 *   fechaEmisionFiniquito, numeroDeCaso, numeroDeReclamo
 *
 * CAPTURADO en el formulario: moneda del pago (se muestra en "Monto Aprobado (moneda)").
 *
 * CAPTURADOS en el formulario, por cada beneficiario (OPCIONALES):
 *   nombre completo, porcentaje (%) y monto aprobado (Q).
 *   Máximo 5 beneficiarios en la plantilla.
 *
 * La carta SIEMPRE se genera y se adjunta al caso, vengan o no beneficiarios.
 * Los problemas con los datos de beneficiarios se informan en "advertencia",
 * nunca detienen la generación.
 */
public with sharing class VOB_Finiquito {

    private static final Integer MAX_BENEFICIARIOS = 5;

    // ------------------------------------------------------------------
    // Entrada
    // ------------------------------------------------------------------
    public class Request {

        @InvocableVariable(label='Id del Caso' required=true
                           description='Record Id del caso de reclamo')
        public Id idDelCaso;

        // ---------- capturados en el formulario (opcionales) ----------
        @InvocableVariable(label='Nombres de los beneficiarios'
                           description='Opcional. Una entrada por beneficiario, máximo 5')
        public List<String> nombresBeneficiarios;

        @InvocableVariable(label='Porcentajes de los beneficiarios'
                           description='Opcional. Mismo orden que los nombres')
        public List<Decimal> porcentajesBeneficiarios;

        @InvocableVariable(label='Montos aprobados de los beneficiarios'
                           description='Opcional. Mismo orden que los nombres')
        public List<Decimal> montosBeneficiarios;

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

        @InvocableVariable(label='Fecha de emisión del finiquito'
                           description='Vacío = fecha de hoy')
        public Date fechaEmisionFiniquito;

        @InvocableVariable(label='Moneda'
                           description='Moneda del pago (ej. USD, Q). Se muestra en la columna Monto Aprobado de la carta')
        public String moneda;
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

        @InvocableVariable(label='Advertencia'
                           description='Avisos que no impiden generar el documento')
        public String advertencia;

        @InvocableVariable(label='Monto total aprobado'
                           description='Suma de los montos de todos los beneficiarios')
        public Decimal montoTotalAprobado;
    }

    // ------------------------------------------------------------------
    // Acción
    // ------------------------------------------------------------------
    @InvocableMethod(label='VOB - Generar Finiquito de Indemnización'
                     description='RF-04. Autocompleta desde el caso y genera el PDF')
    public static List<Response> generar(List<Request> peticiones) {

        List<Response> resultados = new List<Response>();

        Set<Id> idsDeCasos = new Set<Id>();
        for (Request r : peticiones) { idsDeCasos.add(r.idDelCaso); }

        Map<Id, Case> casosPorId = new Map<Id, Case>([
            SELECT Id, CaseNumber,
                   Agency_Claim_Number__c,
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
            res.seAdjuntoAlCaso = false;
            List<String> avisos = new List<String>();

            // Único bloqueo: sin caso no hay dónde adjuntar.
            Case caso = casosPorId.get(r.idDelCaso);
            if (caso == null) {
                res.mensajeDeError = 'No se encontró el caso ' + r.idDelCaso;
                resultados.add(res);
                continue;
            }

            List<String>  nombres = r.nombresBeneficiarios     == null ? new List<String>()  : r.nombresBeneficiarios;
            List<Decimal> pcts    = r.porcentajesBeneficiarios == null ? new List<Decimal>() : r.porcentajesBeneficiarios;
            List<Decimal> montos  = r.montosBeneficiarios      == null ? new List<Decimal>() : r.montosBeneficiarios;

            // Avisos (no detienen la generación).
            Integer filas = Math.max(nombres.size(), Math.max(pcts.size(), montos.size()));

            if (filas == 0) {
                avisos.add('Se generó el finiquito sin beneficiarios.');
            }
            if (filas > 0
                && (nombres.size() != pcts.size() || nombres.size() != montos.size())) {
                avisos.add('Las listas de beneficiarios no tienen la misma cantidad de elementos '
                         + '(nombres: ' + nombres.size() + ', porcentajes: ' + pcts.size()
                         + ', montos: ' + montos.size() + '). Los datos faltantes quedan en blanco.');
            }
            if (filas > MAX_BENEFICIARIOS) {
                avisos.add('Se recibieron ' + filas + ' beneficiarios; la carta muestra solo los primeros '
                         + MAX_BENEFICIARIOS + '.');
            }

            PageReference pdf = Page.VOB_Carta_Finiquito_GT;
            Map<String, String> p = pdf.getParameters();

            // Autocompletados: gana el Flow, si no el caso.
            p.put('policyNo',        valor(r.numeroDePoliza,     polizaDelCaso(caso)));
            p.put('policyHolder',    valor(r.contratante,         caso.Account != null ? caso.Account.Name : null));
            p.put('insuredName',     valor(r.nombreDelAsegurado,  aseguradoDelCaso(caso)));
            p.put('claimCaseNumber', valor(r.numeroDeCaso,        caso.CaseNumber));
            p.put('claimNumber',     valor(r.numeroDeReclamo,     caso.Agency_Claim_Number__c));

            Date fechaEmision = r.fechaEmisionFiniquito == null
                              ? Date.today()
                              : r.fechaEmisionFiniquito;
            p.put('issueDate',  fechaLarga(fechaEmision));
            p.put('letterDate', fechaLarga(fechaEmision));

            // Beneficiarios: lo que venga se imprime, lo que falte queda en blanco.
            Decimal total           = 0;
            Decimal sumaPorcentajes = 0;
            Boolean hayPorcentajes  = false;

            for (Integer i = 0; i < MAX_BENEFICIARIOS; i++) {
                String n = String.valueOf(i + 1);

                String  nombre = i < nombres.size() ? nombres[i] : null;
                Decimal pct    = i < pcts.size()    ? pcts[i]    : null;
                Decimal monto  = i < montos.size()  ? montos[i]  : null;

                p.put('ben' + n + 'Name',   String.isBlank(nombre) ? '' : nombre.trim());
                p.put('ben' + n + 'Pct',    pct   == null ? '' : pct.stripTrailingZeros().toPlainString() + '%');
                p.put('ben' + n + 'Amount', monto == null ? '' : monto.setScale(2).format());

                if (monto != null) { total += monto; }
                if (pct   != null) { sumaPorcentajes += pct; hayPorcentajes = true; }
            }

            p.put('totalAmount', total.setScale(2).format());

            // Moneda del pago: encabezado "Monto Aprobado (USD)", "(Q)", etc.
            if (String.isBlank(r.moneda)) {
                p.put('currency', '');
                avisos.add('No se indicó la moneda del pago; la columna de montos sale sin moneda.');
            } else {
                p.put('currency', monedaParaCarta(r.moneda));
            }
            res.montoTotalAprobado = total.setScale(2);

            if (hayPorcentajes && sumaPorcentajes != 100) {
                avisos.add('Los porcentajes suman ' + sumaPorcentajes
                         + '% en lugar de 100%. Revise la distribución.');
            }

            res.advertencia = avisos.isEmpty() ? null : String.join(avisos, ' ');
            res.urlDelPdf   = pdf.getUrl();

            String error = VOB_CartaPdfService.attach(
                'VOB_Carta_Finiquito_GT', r.idDelCaso, p, 'Finiquito de Indemnización');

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

    // ------------------------------------------------------------------
    // Utilidades
    // ------------------------------------------------------------------
    private static String valor(String desdeFlow, String desdeCaso) {
        if (String.isNotBlank(desdeFlow)) { return desdeFlow; }
        if (String.isNotBlank(desdeCaso)) { return desdeCaso; }
        return '-';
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