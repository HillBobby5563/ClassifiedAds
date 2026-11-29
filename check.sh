#!/bin/bash
ok=1
for name in backend frontend db; do
ready=$(kubectl get deployment $name -o jsonpath='{.status.readyReplicas}')
  if [ "${ready:-0}" -lt 1 ]; then
    echo "$name FAIL."
    ok=0
  else
    echo "$name OK."
  fi
done

URL=$(minikube service frontend --url)
if curl -sf "$URL/api/listings" > /dev/null; then
  echo "Web is working."
else
  echo "Web is not working."
  ok=0
fi

if [ $ok -eq 1 ]; then
  echo "All services are working."
else
  echo "Some services are not working."
  exit 1
fi
 
