/**
 * Pruebas de VOB_ExGratia (RF-05).
 *
 * No depende de Insurance Policy ni de campos personalizados del caso:
 * los valores llegan desde el "Flow" (Request) o caen al valor por defecto '-'.
 * La generación del PDF la hace VOB_CartaPdfService; aquí se valida que la
 * respuesta sea coherente (adjuntado = sin error) y, si se adjuntó, que el
 * archivo quede ligado al caso.
 */
@IsTest
private class VOB_ExGratia_Test {

    @TestSetup
    static void crearDatos() {
        Account cuenta = new Account(Name = 'Contratante Prueba ExGratia');
        insert cuenta;

        insert new Case(
            Subject   = 'Caso prueba Ex Gratia',
            AccountId = cuenta.Id
        );
    }

    private static Case caso() {
        return [SELECT Id, CaseNumber FROM Case LIMIT 1];
    }

    private static void validarRespuesta(VOB_ExGratia.Response res, Id idCaso) {
        Assert.isNotNull(res, 'Debe devolver una respuesta');
        Assert.isNotNull(res.urlDelPdf, 'Debe devolver la URL del PDF');
        Assert.isTrue(res.urlDelPdf.containsIgnoreCase('VOB_Carta_ExGratia_GT'),
                      'La URL debe apuntar a la página Ex Gratia');
        Assert.areEqual(res.mensajeDeError == null, res.seAdjuntoAlCaso,
                        'Adjuntado y mensaje de error deben ser coherentes');

        if (res.seAdjuntoAlCaso) {
            Integer archivos = [SELECT COUNT() FROM ContentDocumentLink
                                WHERE LinkedEntityId = :idCaso];
            Assert.isTrue(archivos > 0, 'El PDF debe quedar ligado al caso');
        }
    }

    @IsTest
    static void generaConValoresDelFlow() {
        Case c = caso();

        VOB_ExGratia.Request r = new VOB_ExGratia.Request();
        r.idDelCaso                = c.Id;
        r.sumaPagoExGratia         = 18500;
        r.moneda                   = 'USD';
        r.fundamentoDeLaDecision   = 'Fundamento de prueba.\nSegunda línea.';
        r.numeroDePoliza           = 'POL-001';
        r.contratante              = 'Contratante Flow';
        r.nombreDelAsegurado       = 'Asegurado Flow';
        r.numeroDeCaso             = '00001234';
        r.numeroDeReclamo          = 'REC-001';
        r.agente                   = 'Agente Flow';
        r.fechaEmisionNotificacion = Date.newInstance(2026, 10, 29);

        Test.startTest();
        List<VOB_ExGratia.Response> res = VOB_ExGratia.generar(new List<VOB_ExGratia.Request>{ r });
        Test.stopTest();

        Assert.areEqual(1, res.size());
        validarRespuesta(res[0], c.Id);
    }

    @IsTest
    static void generaConValoresDelCaso() {
        Case c = caso();

        VOB_ExGratia.Request r = new VOB_ExGratia.Request();
        r.idDelCaso        = c.Id;
        r.sumaPagoExGratia = 1000.5;
        r.moneda           = 'GTQ';
        // Sin fundamento ni autocompletados: usa los del caso, la fecha de hoy o '-'.

        Test.startTest();
        List<VOB_ExGratia.Response> res = VOB_ExGratia.generar(new List<VOB_ExGratia.Request>{ r });
        Test.stopTest();

        validarRespuesta(res[0], c.Id);
    }

    @IsTest
    static void sinMontoDevuelveError() {
        VOB_ExGratia.Request r = new VOB_ExGratia.Request();
        r.idDelCaso = caso().Id;

        Test.startTest();
        VOB_ExGratia.Response res = VOB_ExGratia.generar(new List<VOB_ExGratia.Request>{ r })[0];
        Test.stopTest();

        Assert.isFalse(res.seAdjuntoAlCaso);
        Assert.isTrue(res.mensajeDeError.contains('obligatoria'));
    }

    @IsTest
    static void sinMonedaDevuelveError() {
        VOB_ExGratia.Request r = new VOB_ExGratia.Request();
        r.idDelCaso        = caso().Id;
        r.sumaPagoExGratia = 500;

        Test.startTest();
        VOB_ExGratia.Response res = VOB_ExGratia.generar(new List<VOB_ExGratia.Request>{ r })[0];
        Test.stopTest();

        Assert.isFalse(res.seAdjuntoAlCaso);
        Assert.isTrue(res.mensajeDeError.contains('moneda'));
    }

    @IsTest
    static void casoInexistenteDevuelveError() {
        Id idFalso = Id.valueOf(Case.SObjectType.getDescribe().getKeyPrefix() + '000000000001');

        VOB_ExGratia.Request r = new VOB_ExGratia.Request();
        r.idDelCaso        = idFalso;
        r.sumaPagoExGratia = 100;

        Test.startTest();
        VOB_ExGratia.Response res = VOB_ExGratia.generar(new List<VOB_ExGratia.Request>{ r })[0];
        Test.stopTest();

        Assert.isFalse(res.seAdjuntoAlCaso);
        Assert.isTrue(res.mensajeDeError.startsWith('No se encontró el caso'));
    }

    @IsTest
    static void llaveDeFundamentoVencidaDevuelveError() {
        VOB_ExGratia.Request r = new VOB_ExGratia.Request();
        r.idDelCaso          = caso().Id;
        r.sumaPagoExGratia   = 500;
        r.moneda             = 'USD';
        r.llaveFundamento    = 'fnoexiste123';

        Test.startTest();
        VOB_ExGratia.Response res = VOB_ExGratia.generar(new List<VOB_ExGratia.Request>{ r })[0];
        Test.stopTest();

        Assert.isFalse(res.seAdjuntoAlCaso);
        Assert.isTrue(res.mensajeDeError.contains('ya no está disponible'));
    }
}
