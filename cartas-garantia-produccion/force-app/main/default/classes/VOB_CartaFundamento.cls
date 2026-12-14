/**
 * Fundamento de la decisión para las cartas PDF (Ex Gratia y Negatoria).
 *
 * El fundamento puede ser muy largo y no cabe en la URL de la página PDF (máximo 4,096
 * caracteres). Por eso se guarda en Platform Cache y la página solo recibe una llave.
 *
 * IMPORTANTE: lo guardado en la caché solo es visible para otros procesos cuando termina la
 * transacción. Como el PDF se genera en la misma transacción que la acción de la carta, el
 * fundamento se guarda ANTES, con la acción "VOB - Guardar Fundamento de la Decisión", en un
 * paso anterior del Flow (antes de la pantalla de vista previa). La pantalla cierra esa
 * transacción y, cuando se genera la carta, el fundamento ya está disponible.
 *
 * Requisito: partición de Platform Cache "VOB" con capacidad de Org Cache.
 *
 * También es el controlador de las páginas VOB_Carta_ExGratia_GT y VOB_Carta_Negatoria_Gt.
 */
public with sharing class VOB_CartaFundamento {

    public static final String PARTICION = 'local.VOB';
    /** 1 hora: da tiempo a revisar la vista previa antes de generar la carta. */
    private static final Integer SEGUNDOS_EN_CACHE = 3600;

    // ------------------------------------------------------------------
    // Acción del Flow: guardar el fundamento antes de la vista previa
    // ------------------------------------------------------------------
    public class Request {
        @InvocableVariable(label='Fundamento de la decisión' required=true
                           description='Texto escrito en el formulario')
        public String fundamento;
    }

    public class Response {
        @InvocableVariable(label='Llave del fundamento'
                           description='Pásela a la acción de la carta en "Llave del fundamento"')
        public String llaveFundamento;

        @InvocableVariable(label='Mensaje de error'
                           description='Vacío si se guardó bien')
        public String mensajeDeError;
    }

    @InvocableMethod(label='VOB - Guardar Fundamento de la Decisión'
                     description='Guarda el fundamento en Platform Cache y devuelve la llave para la carta. Debe ir antes de la pantalla de vista previa.')
    public static List<Response> guardarDesdeFlow(List<Request> peticiones) {
        List<Response> resultados = new List<Response>();
        for (Request r : peticiones) {
            Response res = new Response();
            if (String.isBlank(r.fundamento)) {
                res.mensajeDeError = 'El fundamento de la decisión está vacío.';
            } else {
                res.llaveFundamento = guardar(aHtml(r.fundamento));
                if (res.llaveFundamento == null) {
                    res.mensajeDeError = 'No se pudo guardar el fundamento. Revise que exista la '
                                       + 'partición de Platform Cache "VOB".';
                }
            }
            resultados.add(res);
        }
        return resultados;
    }

    // ------------------------------------------------------------------
    // Utilidades
    // ------------------------------------------------------------------
    /** Guarda el HTML y devuelve la llave; null si no hay texto o la caché no está disponible. */
    public static String guardar(String fundamentoHtml) {
        if (String.isBlank(fundamentoHtml)) { return null; }
        try {
            String llave = 'f' + EncodingUtil.convertToHex(Crypto.generateAesKey(128));
            Cache.Org.getPartition(PARTICION).put(llave, fundamentoHtml, SEGUNDOS_EN_CACHE);
            return llave;
        } catch (Exception e) {
            return null;
        }
    }

    /** true si la llave existe en la caché (el fundamento no ha vencido). */
    public static Boolean existe(String llave) {
        if (String.isBlank(llave) || !llave.trim().isAlphanumeric()) { return false; }
        try {
            return Cache.Org.getPartition(PARTICION).contains(llave.trim());
        } catch (Exception e) {
            return false;
        }
    }

    /**
     * Convierte el texto del Flow en HTML seguro: codifica & < > " y pone cada línea en su
     * propio bloque (así el justificado no estira la última línea de cada párrafo).
     */
    public static String aHtml(String texto) {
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

    // ------------------------------------------------------------------
    // Controlador de las páginas
    // ------------------------------------------------------------------
    /** Lo que imprime la página: primero busca en la caché; si no, usa el parámetro de la URL. */
    public String fundamento {
        get {
            Map<String, String> prm = ApexPages.currentPage().getParameters();
            String llave = prm.get('decisionKey');
            if (String.isNotBlank(llave) && llave.isAlphanumeric()) {
                try {
                    Object valor = Cache.Org.getPartition(PARTICION).get(llave);
                    if (valor != null) { return (String) valor; }
                } catch (Exception e) {
                    // Caché no disponible: se usa el parámetro de la URL.
                }
            }
            String directo = prm.get('decisionBasis');
            return directo == null ? '' : directo;
        }
    }
}