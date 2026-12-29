import copy,unittest
import cypress_probe as p
class ProbeReceiptTest(unittest.TestCase):
    def receipt(self,bulk):
        groups=[]
        for kind in ("grass","sedge"):
            for b in ([False,True] if bulk else [False]):
                groups.append({"kind":kind,"bulk":b,"poses":3,"cells":2,"batches":6,"lod_slots":9,"transform_calls":0 if b else 9,"buffer_calls":6 if b else 0,"buffer_bytes":432 if b else 0})
        return {"source":p.SOURCE,"place":"cypress_bayou","ok":True,"bake_key":"1"*64,"bake_sha256":"2"*64,
            "measurement":"standalone_worker_cpu_api_wall_only","compressed_bytes":400,"uncompressed_bytes":1000,
            "samples":[{"iteration":1,"parts":3,"ground":{"collision_children":1,"triangles":2},"shore_base_groups":groups}]}
    def test_valid(self):
        self.assertTrue(p.valid_record(self.receipt(False),1,False))
        self.assertTrue(p.valid_record(self.receipt(True),1,True))
    def test_fail_closed(self):
        row=self.receipt(True);row["samples"][0]["shore_base_groups"][1]["buffer_bytes"]+=4
        self.assertFalse(p.valid_record(row,1,True))
        row=self.receipt(True);row["source"]="3"*40
        self.assertFalse(p.valid_record(row,1,True))
        row=self.receipt(True);row["samples"][0]["ground"]["collision_children"]=0
        self.assertFalse(p.valid_record(row,1,True))
        self.assertFalse(p.valid_record(self.receipt(False),2,False))
if __name__=="__main__":unittest.main()
