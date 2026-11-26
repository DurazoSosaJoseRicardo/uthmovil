import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:uthmovil/models.dart';
import 'package:uthmovil/orionis_mapper.dart';
import 'package:uthmovil/professor_api.dart';

void main() {
  const local = CampusBuilding(id: 1,code: 'A',name: 'Rectoría',
    category: 'Administrativo',description: 'Del croquis',services: ['Rectoría'],
    keywords: ['rectoria'],hours: 'Por confirmar',imageX: 72.9,imageY: 30.48,
    gpsPoints: [], photos: []);

  test('Fusionar por código conserva punto visual y usa ID de Orionis', () {
    final b=mergeOrionis(local, {
      'id':25,'codigo':'A','nombre':'Edificio A',
      'descripcion':'Oficinas administrativas',
      'categoria': {'id':27,'nombre':'Administrativo'},
      'dependencias':'Rectoría, RRHH, Finanzas',
      'etiquetas':[{'id':1,'nombre':'finanzas'}],
      'accesos': [],
    });
    expect(b.id,1);
    expect(b.serverId,'25');
    expect(b.code,'A');
    expect(b.imageX,72.9);
    expect(b.imageY,30.48);
    expect(b.name,'Edificio A');
    expect(b.croquisName,'Rectoría');
    expect(b.services,contains('RRHH'));
    expect(b.matches('finanzas'),isTrue);
  });

  test('Solo se utilizan entradas GPS, no puntos del perímetro', () {
    final b=mergeOrionis(local,{
      'id':25,'codigo':'A','nombre':'Edificio A',
      'accesos': [
        {'nombre':'Perimetro NorPoniente','latitud':29.008,'longitud':-110.902,
          'tipo_punto':'PERIMETRO','es_principal':false},
        {'nombre':'Entrada principal','latitud':29.0085,'longitud':-110.9025,
          'tipo_punto':'ENTRADA_PRINCIPAL','es_principal':true},
        {'nombre':'Sin GPS','latitud':null,'longitud':null,
          'tipo_punto':'ENTRADA_PRINCIPAL'},
      ],
    });
    expect(b.gpsPoints.length,1);
    expect(b.hasGpsAccess,isTrue);
    expect(b.gpsPoints.single.label,'Entrada principal');
  });

  test('Se desenvuelve success/message/data y respeta las seis rutas', () async {
    final calls=<String>[];
    final api=ProfessorApi('https://orionis.osoware.com/',client:MockClient((request) async {
      calls.add(request.url.path);
      return http.Response('{"success":true,"message":"ok","data":[]}',200,
        headers: {'content-type':'application/json'});
    }));
    expect(apiItems(await api.synchronize()),isEmpty);
    await api.buildings();
    await api.building('25');
    await api.accesses('25');
    await api.categories();
    await api.tags();
    expect(calls,[
      '/api/v1/sincronizar',
      '/api/v1/edificios',
      '/api/v1/edificios/25',
      '/api/v1/edificios/25/accesos',
      '/api/v1/categorias',
      '/api/v1/etiquetas',
    ]);
    api.close();
  });
}
