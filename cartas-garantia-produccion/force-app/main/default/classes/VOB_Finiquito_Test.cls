/**
 * Pruebas de VOB_Finiquito (RF-04), versión que SIEMPRE genera la carta.
 *
 * Cubre: beneficiarios completos, sin beneficiarios, listas de distinto
 * tamaño, más de 5 beneficiarios, porcentajes que no suman 100 y caso
 * inexistente.
 */
@IsTest
private class VOB_Finiquito_Test {

    @TestSetup
    static void crearDatos() {
        Account cuenta = new Account(Name = 'Contratante Prueba Finiquito');
        insert cuenta;

        insert new Case(
            Subject   = 'Caso prueba Finiquito',
            AccountId = cuenta.Id
        );
    }

    private static Id idCaso() {
        return [SELECT Id FROM Case LIMIT 1].Id;
    }

    private static VOB_Finiquito.Response ejecutar(VOB_Finiquito.Request r) {
        Test.startTest();
        List<VOB_Finiquito.Response> res =
            VOB_Finiquito.generar(new List<VOB_Finiquito.Request>{ r });
        Test.stopTest();
        Assert.areEqual(1, res.size());
        return res[0];
    }

    private static void validarGenerada(VOB_Finiquito.Response res, Id caso) {
        Assert.isNotNull(res.urlDelPdf, 'La carta debe generarse');
        Assert.isTrue(res.urlDelPdf.containsIgnoreCase('VOB_Carta_Finiquito_GT'));
        Assert.areEqual(res.mensajeDeError == null, res.seAdjuntoAlCaso,
                        'Adjuntado y mensaje de error deben ser coherentes');

        if (res.seAdjuntoAlCaso) {
            Integer archivos = [SELECT COUNT() FROM ContentDocumentLink
                                WHERE LinkedEntityId = :caso];
            Assert.isTrue(archivos > 0, 'El PDF debe quedar ligado al caso');
        }
    }

    @IsTest
    static void beneficiariosCompletos() {
        Id caso = idCaso();

        VOB_Finiquito.Request r = new VOB_Finiquito.Request();
        r.idDelCaso                = caso;
        r.nombresBeneficiarios     = new List<String>{ 'Beneficiario Uno', 'Beneficiario Dos' };
        r.porcentajesBeneficiarios = new List<Decimal>{ 60, 40 };
        r.montosBeneficiarios      = new List<Decimal>{ 6000, 4000 };
        r.numeroDePoliza           = 'POL-001';
        r.contratante              = 'Contratante Flow';
        r.nombreDelAsegurado       = 'Asegurado Flow';
        r.numeroDeCaso             = '00001234';
        r.numeroDeReclamo          = 'REC-001';
        r.fechaEmisionFiniquito    = Date.newInstance(2026, 1, 15);
        r.moneda                   = 'USD';

        VOB_Finiquito.Response res = ejecutar(r);

        validarGenerada(res, caso);
        Assert.areEqual(10000.00, res.montoTotalAprobado);
        Assert.isNull(res.advertencia, 'Datos completos no deben generar advertencias');
    }

    @IsTest
    static void sinBeneficiariosIgualGenera() {
        Id caso = idCaso();

        VOB_Finiquito.Request r = new VOB_Finiquito.Request();
        r.idDelCaso = caso;

        VOB_Finiquito.Response res = ejecutar(r);

        validarGenerada(res, caso);
        Assert.areEqual(0, res.montoTotalAprobado);
        Assert.isTrue(res.advertencia.contains('sin beneficiarios'));
    }

    @IsTest
    static void listasDeDistintoTamanoIgualGenera() {
        Id caso = idCaso();

        VOB_Finiquito.Request r = new VOB_Finiquito.Request();
        r.idDelCaso                = caso;
        r.nombresBeneficiarios     = new List<String>{ 'Uno', 'Dos' };
        r.porcentajesBeneficiarios = new List<Decimal>{ 100 };
        r.montosBeneficiarios      = new List<Decimal>();

        VOB_Finiquito.Response res = ejecutar(r);

        validarGenerada(res, caso);
        Assert.isTrue(res.advertencia.contains('misma cantidad'));
    }

    @IsTest
    static void masDeCincoYPorcentajesIncorrectos() {
        Id caso = idCaso();

        VOB_Finiquito.Request r = new VOB_Finiquito.Request();
        r.idDelCaso                = caso;
        r.nombresBeneficiarios     = new List<String>{ 'A', 'B', 'C', 'D', 'E', 'F' };
        r.porcentajesBeneficiarios = new List<Decimal>{ 10, 10, 10, 10, 10.5, 10 };
        r.montosBeneficiarios      = new List<Decimal>{ 1, 2, 3, 4, 5, 6 };

        VOB_Finiquito.Response res = ejecutar(r);

        validarGenerada(res, caso);
        Assert.isTrue(res.advertencia.contains('solo los primeros'));
        Assert.isTrue(res.advertencia.contains('en lugar de 100%'));
        // Solo se suman los 5 que caben en la carta.
        Assert.areEqual(15.00, res.montoTotalAprobado);
    }

    @IsTest
    static void casoInexistenteDevuelveError() {
        VOB_Finiquito.Request r = new VOB_Finiquito.Request();
        r.idDelCaso = Id.valueOf(Case.SObjectType.getDescribe().getKeyPrefix() + '000000000001');

        VOB_Finiquito.Response res = ejecutar(r);

        Assert.isFalse(res.seAdjuntoAlCaso);
        Assert.isNull(res.urlDelPdf);
        Assert.isTrue(res.mensajeDeError.startsWith('No se encontró el caso'));
    }
}