/**
 * Pruebas de VOB_CartaNegatoria (RF-03).
 */
@IsTest
private class VOB_CartaNegatoria_Test {

    @TestSetup
    static void crearDatos() {
        Account cuenta = new Account(Name = 'Contratante Prueba Negatoria');
        insert cuenta;

        Contact reclamante = new Contact(
            LastName  = 'Reclamante Prueba',
            AccountId = cuenta.Id
        );
        insert reclamante;

        insert new Case(
            Subject   = 'Caso prueba Negatoria',
            AccountId = cuenta.Id,
            ContactId = reclamante.Id
        );
    }

    private static Id idCaso() {
        return [SELECT Id FROM Case LIMIT 1].Id;
    }

    private static VOB_CartaNegatoria.Response ejecutar(VOB_CartaNegatoria.Request r) {
        Test.startTest();
        List<VOB_CartaNegatoria.Response> res =
            VOB_CartaNegatoria.generar(new List<VOB_CartaNegatoria.Request>{ r });
        Test.stopTest();
        Assert.areEqual(1, res.size());
        return res[0];
    }

    private static void validarGenerada(VOB_CartaNegatoria.Response res, Id caso) {
        Assert.isNotNull(res.urlDelPdf, 'La carta debe generarse');
        Assert.isTrue(res.urlDelPdf.containsIgnoreCase('VOB_Carta_Negatoria_Gt'));
        Assert.areEqual(res.mensajeDeError == null, res.seAdjuntoAlCaso,
                        'Adjuntado y mensaje de error deben ser coherentes');

        if (res.seAdjuntoAlCaso) {
            Integer archivos = [SELECT COUNT() FROM ContentDocumentLink
                                WHERE LinkedEntityId = :caso];
            Assert.isTrue(archivos > 0, 'El PDF debe quedar ligado al caso');
        }
    }

    @IsTest
    static void generaConValoresDelFlow() {
        Id caso = idCaso();

        VOB_CartaNegatoria.Request r = new VOB_CartaNegatoria.Request();
        r.idDelCaso              = caso;
        r.numeroDeReclamo        = 'REC-001';
        r.tipoDeReclamo          = 'Gastos Médicos';
        r.fundamentoDeLaDecision = 'Fundamento de prueba.';
        r.numeroDePoliza         = 'POL-001';
        r.contratante            = 'Contratante Flow';
        r.nombreDelAsegurado     = 'Asegurado Flow';
        r.nombreDelReclamante    = 'Reclamante Flow';
        r.numeroDeCaso           = '00001234';
        r.agente                 = 'Agente Flow';
        r.fechaDeEmision         = Date.newInstance(2026, 3, 1);

        validarGenerada(ejecutar(r), caso);
    }

    @IsTest
    static void generaConValoresDelCaso() {
        Id caso = idCaso();

        VOB_CartaNegatoria.Request r = new VOB_CartaNegatoria.Request();
        r.idDelCaso = caso;
        // Sin datos del formulario: reclamante = Contact del caso, fecha = hoy, resto '-'.

        validarGenerada(ejecutar(r), caso);
    }

    @IsTest
    static void casoInexistenteDevuelveError() {
        VOB_CartaNegatoria.Request r = new VOB_CartaNegatoria.Request();
        r.idDelCaso = Id.valueOf(Case.SObjectType.getDescribe().getKeyPrefix() + '000000000001');

        VOB_CartaNegatoria.Response res = ejecutar(r);

        Assert.isFalse(res.seAdjuntoAlCaso);
        Assert.isTrue(res.mensajeDeError.startsWith('No se encontró el caso'));
    }

    @IsTest
    static void llaveDeFundamentoVencidaDevuelveError() {
        VOB_CartaNegatoria.Request r = new VOB_CartaNegatoria.Request();
        r.idDelCaso          = idCaso();
        r.llaveFundamento    = 'fnoexiste123';

        Test.startTest();
        VOB_CartaNegatoria.Response res = VOB_CartaNegatoria.generar(new List<VOB_CartaNegatoria.Request>{ r })[0];
        Test.stopTest();

        Assert.isFalse(res.seAdjuntoAlCaso);
        Assert.isTrue(res.mensajeDeError.contains('ya no está disponible'));
    }
}